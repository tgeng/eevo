extends Node3D

## A4「深碧绒石星盘球台厅 · 0.0g 失重斯诺克台球」（F7 原型）总控脚本
## 与 F6 弹球大厅（1.0g 狂闹撞柱海）形成彻底“一疯一静”反差：
## - 永久 0.0g 真空深碧绒石台面（26.0m × 14.0m，四周 1.5m 厚 SOLID(0) 实体黄铜库边，零 BRITTLE 承重墙，零深渊尖刺）
## - 固定全景稳镜 (0.0, 7.0, 22.8) fov=42°，零晃晕
## - 6 口星渊球袋（四角 + 上下中），只吸球不吸人（D-40 零死坑）
## - 1 银白母球 + 6 彩玉球 + 1 压轴黑 8 球（纯解析 2D 多子步弹性圆碰撞，60fps 零穿墙）
## - 真时停 1.3s（Engine.time_scale = 0.0 + 真实墙钟）+ 缩短金箭头 + 实时 2 次反库虚线轨迹 + 传球目标虚线
## - 彩玉入袋 8 HP（2.2s 连袋暴击 12 HP）+ 满蓝 + 1 爆槽；清光彩球黑 8 亮金解锁 -> 20 HP 核爆清台！
## - 未清彩球误进黑 8 安全归位无罚死（D-31）；Boss 失误进球不掉自身血（D-68）

const TABLE_MIN_X: float = -13.0
const TABLE_MAX_X: float = 13.0
const TABLE_MIN_Y: float = 0.0
const TABLE_MAX_Y: float = 14.0

const CUE_RADIUS: float = 0.42
const COLOR_RADIUS: float = 0.40
const BLACK8_RADIUS: float = 0.44
const POCKET_CAPTURE_RADIUS: float = 0.96
const POCKET_PULL_RADIUS: float = 1.90
const VORTEX_PULL_MULT: float = 1.65

# 6 口星渊球袋：四角 + 上下中
const POCKET_POSITIONS: Array[Vector2] = [
	Vector2(-12.35, 13.35),
	Vector2(0.0, 13.55),
	Vector2(12.35, 13.35),
	Vector2(-12.35, 0.65),
	Vector2(0.0, 0.45),
	Vector2(12.35, 0.65),
]

const CUE_HOME_POS := Vector2(-7.4, 7.0)
const BLACK8_HOME_POS := Vector2(3.8, 7.0)
const BLACK8_CENTER_SPOT := Vector2(0.0, 7.0)

# P1 开局 6 颗彩玉球（清晰色盲友好高对比色相 + 整洁几何三角阵）
const P1_COLOR_BALL_SPECS: Array[Dictionary] = [
	{"pos": Vector2(1.8, 7.0), "color": Color(0.92, 0.28, 0.26), "name": "绯玉红"},
	{"pos": Vector2(2.8, 7.6), "color": Color(0.98, 0.78, 0.24), "name": "琥珀金"},
	{"pos": Vector2(2.8, 6.4), "color": Color(0.24, 0.88, 0.82), "name": "青瓷青"},
	{"pos": Vector2(3.8, 8.2), "color": Color(0.28, 0.56, 0.96), "name": "湛蓝玉"},
	{"pos": Vector2(3.8, 5.8), "color": Color(0.76, 0.36, 0.90), "name": "绛紫玉"},
	{"pos": Vector2(4.8, 7.0), "color": Color(0.32, 0.86, 0.42), "name": "莲翠绿"},
]

# P2「重摆残局」4 颗彩玉球（4×8=32 HP -> 36-32=4 HP，留足压轴黑 8 亮金 20 HP 核爆清台！）
const P2_RERACK_POSITIONS: Array[Vector2] = [
	Vector2(-2.2, 8.8),
	Vector2(2.2, 8.8),
	Vector2(-2.2, 5.2),
	Vector2(2.2, 5.2),
]

const BALL_RESTITUTION: float = 0.96
const WALL_RESTITUTION: float = 0.94
const ZERO_G_DRAG: float = 0.42
const STOP_SPEED_EPS: float = 0.12

const AIM_FREEZE_DURATION: float = 1.30
const AIM_SHOT_SPEED: float = 24.5
const HEAVY_BREAK_SPEED: float = 28.0
const COMBO_WINDOW: float = 2.20
const MAX_TRAJ_LEN: float = 44.0

const CUE_DASH_POOL: int = 72
const TARGET_DASH_POOL: int = 18
const PLAYER_SPAWN_POS := Vector3(-9.6, 7.0, 0.0)

const MIX_RATE: float = 44100.0

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossBilliards = $BossBilliards
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var table_decor_root: Node3D = $TableDecor
@onready var balls_root: Node3D = $Balls
@onready var pockets_root: Node3D = $Pockets
@onready var trajectory_root: Node3D = $TrajectoryVFX
@onready var escape_door_area: Area3D = $Arena/EscapeZone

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
@onready var balls_left_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BallsLabel
@onready var black8_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/Black8Label
@onready var combo_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/ComboLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 台球核心数据与统计（供 HUD 与冒烟测试直接核对）
var balls: Array[Dictionary] = []
var black8_unlocked: bool = false
var combo_timer: float = 0.0
var combo_count: int = 0
var vortex_timer: float = 0.0
var color_balls_pocketed: int = 0
var black8_foul_resets: int = 0
var last_pocket_damage: int = 0
var last_black8_damage: int = 0
var shot_count: int = 0

# 真时停 2 次反库瞄准运行态
var aim_freeze_active: bool = false
var aim_timer: float = 0.0
var aim_ball_idx: int = 0
var aim_dir: Vector2 = Vector2.RIGHT
var aim_last_ticks_usec: int = 0
var aim_require_lb_release: bool = false
var aim_require_b_release: bool = false
var aim_reentry_cd: float = 0.0
var last_trajectory: Dictionary = {}
var _aim_confirm_was_down: Dictionary = {}

# 辅助输入边沿与视觉池
var _lb_was_down: bool = false
var _attack_was_down: bool = false
var _iron_was_down: bool = false
var _escape_grace_timer: float = 0.6
var _quit_confirm_timer: float = 0.0
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.14
var _hitstop_active: bool = false
var _orbit_time: float = 0.0
var _sys_font: SystemFont = null
var _hp_pips: Array[ColorRect] = []
var _pocket_rings: Array[Node3D] = []
var _cue_dash_pool: Array[MeshInstance3D] = []
var _target_dash_pool: Array[MeshInstance3D] = []
var _bounce_markers: Array[MeshInstance3D] = []
var _ghost_ring: MeshInstance3D = null
var _aim_arrow: Node3D = null
var _aim_arrow_mat: StandardMaterial3D = null
var _pocket_cd_player: float = 0.0
var _clack_sound_cd: float = 0.0

# 独立轻量玉球清脆 *嗒!* ASMR 合成器（不修改 audio_chime.gd，_exit_tree 安全停播）
var _clack_player: AudioStreamPlayer = null
var _clack_playback: AudioStreamGeneratorPlayback = null
var _clack_voices: Array[Dictionary] = []


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_setup_jade_clack_audio()
	_build_hp_pips()
	_build_table_decor()
	_build_pockets_visuals()
	_build_trajectory_pool()
	_init_opening_rack()
	_apply_cjk_system_font()

	# 永久 0.0g 真空失重星盘球厅 + 固定全景稳镜（严守 D-18 / D-49）
	if player != null:
		player.audio_chime = audio_chime
		player.gravity_strength = 0.0
		player.gravity_dir = Vector3.ZERO
		player.flipper_override_active = false
		player.respawn_position = PLAYER_SPAWN_POS
		player.global_position = PLAYER_SPAWN_POS
		player.velocity = Vector3.ZERO
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_show_toast)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if camera != null:
		camera.position = Vector3(0.0, 7.0, 22.8)
		camera.fov = 42.0

	if boss != null:
		boss.audio_chime = audio_chime
		boss.set_player_ref(player)
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.re_rack_requested.connect(_on_re_rack_requested)
		boss.heavy_arc_parried.connect(_on_boss_heavy_arc_parried)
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
	_show_toast("0.0g 星盘台球厅！靠近球按 LB / X / B 蓄挥 → 真时停 2 次反库虚线瞄准！", Color(0.46, 0.96, 0.88))


func _exit_tree() -> void:
	# 安全铁律：无条件恢复 Engine.time_scale = 1.0 并停播独立玉球合成器
	aim_freeze_active = false
	Engine.time_scale = 1.0
	_clack_voices.clear()
	_clack_playback = null
	if _clack_player != null:
		_clack_player.stop()
		_clack_player.stream = null


func _process(delta: float) -> void:
	# 推进轻量玉球 *嗒!* 音频缓冲
	_tick_jade_clack_audio()

	# 若主角刚用 LB 吞入 Boss 星玉弹（D-60，此时 time_scale == 0.0 不跑 _physics_process），立刻在 _process 升级为 1.3s 2 次反库瞄准！
	if player != null and player.has_swallowed_projectile and not aim_freeze_active:
		_promote_swallowed_orb_to_aim_freeze()
		return

	# 真时停期间 delta == 0.0，必须以真实墙上时钟推进 1.3s 瞄准倒计时与箭头缩短！
	if aim_freeze_active:
		var now_usec: int = Time.get_ticks_usec()
		var raw_dt: float = clampf(float(now_usec - aim_last_ticks_usec) / 1000000.0, 0.0, 0.1)
		aim_last_ticks_usec = now_usec
		tick_aim_freeze(raw_dt)
		return

	_orbit_time += delta
	_update_visuals(delta)
	_update_camera_shake(delta)
	if boss != null and boss_state_label != null:
		boss_state_label.text = boss.get_state_label()
	_refresh_meta_hud()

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
		_show_toast("1.5 秒内再按 Esc 退出（脱战按 T · 重打按 R）", Color(1.0, 0.84, 0.36))


func _physics_process(delta: float) -> void:
	if aim_freeze_active:
		tick_aim_freeze(0.0)
		return

	aim_reentry_cd = maxf(0.0, aim_reentry_cd - delta)
	_escape_grace_timer = maxf(0.0, _escape_grace_timer - delta)
	_pocket_cd_player = maxf(0.0, _pocket_cd_player - delta)
	_clack_sound_cd = maxf(0.0, _clack_sound_cd - delta)
	if combo_timer > 0.0:
		combo_timer = maxf(0.0, combo_timer - delta)
		if combo_timer == 0.0:
			combo_count = 0
	if vortex_timer > 0.0:
		vortex_timer = maxf(0.0, vortex_timer - delta)

	_apply_zero_g_swim(delta)
	_check_player_aim_triggers()
	_resolve_player_ball_collisions()
	_step_billiards_physics(delta)
	_update_ball_meshes(delta)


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


## ── 永久 0.0g 优雅悬浮游动（不改 eevo_player.gd，静止时平滑归零保留 D-35 回能）──
func _apply_zero_g_swim(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	player.gravity_strength = 0.0
	player.gravity_dir = Vector3.ZERO
	if player.current_state != EevoPlayer.MoveState.NORMAL or player._meteor_active or player._continuous_jet_active or player._dash_timer > 0.0 or player._jet_timer > 0.0 or player.is_parry_whiff_locked():
		return
	var aim_y: float = Input.get_axis(&"move_down", &"move_up")
	if absf(aim_y) > 0.05:
		player.velocity.y = move_toward(player.velocity.y, aim_y * 9.2, 46.0 * delta)
	else:
		player.velocity.y = move_toward(player.velocity.y, 0.0, 28.0 * delta)
	# 额外柔性内界夹持，配合 1.5m SOLID(0) 四墙确保永不出厅
	player.global_position.x = clampf(player.global_position.x, TABLE_MIN_X + 0.45, TABLE_MAX_X - 0.45)
	player.global_position.y = clampf(player.global_position.y, TABLE_MIN_Y + 0.65, TABLE_MAX_Y - 0.65)
	player.global_position.z = 0.0


## ── 触发真时停 2 次反库瞄准（X/J 蓄挥 · B 近身轻抵 · 轻 LB 接母球/玉弹）──
func _check_player_aim_triggers() -> void:
	if player == null or not is_instance_valid(player) or aim_reentry_cd > 0.0:
		_lb_was_down = Input.is_action_pressed(&"bell_tuck")
		_attack_was_down = Input.is_action_pressed(&"attack")
		_iron_was_down = Input.is_action_pressed(&"iron_ball")
		return

	var lb_down: bool = Input.is_action_pressed(&"bell_tuck")
	var atk_down: bool = Input.is_action_pressed(&"attack")
	var iron_down: bool = Input.is_action_pressed(&"iron_ball")
	var just_lb: bool = lb_down and not _lb_was_down
	var just_atk: bool = atk_down and not _attack_was_down
	var just_iron: bool = iron_down and not _iron_was_down
	_lb_was_down = lb_down
	_attack_was_down = atk_down
	_iron_was_down = iron_down

	var p_pos := Vector2(player.global_position.x, player.global_position.y)
	var b_dist: float = 999.0
	if boss != null and is_instance_valid(boss) and not boss.is_defeated:
		b_dist = p_pos.distance_to(Vector2(boss.global_position.x, boss.global_position.y))

	# 1. 轻 LB（未按 B）贴近母球/彩球/黑 8 → 进入 1.3s 2 次反库瞄准！
	if just_lb and not iron_down:
		var near_idx: int = find_nearest_active_ball(p_pos, 2.85, true)
		if near_idx >= 0 and not (boss != null and boss.is_parryable and b_dist <= 3.1):
			enter_aim_freeze(near_idx, true, false)
			return

	# 2. X/J 靠近球挥击（优先于远处的 Boss，若 Boss 紧贴身前 <= 2.1m 则优先给 Boss 挥鞭！）
	if just_atk:
		var near_idx2: int = find_nearest_active_ball(p_pos, 2.60, true)
		if near_idx2 >= 0 and (b_dist > 2.1 or p_pos.distance_to(balls[near_idx2]["pos"]) < b_dist):
			enter_aim_freeze(near_idx2, false, false)
			return

	# 3. 低速按 B 贴近母球/任意球 → 像架好重杆一样进入真时停 2 次反库瞄准！（高速 B 撞球则直接重炮破阵！）
	if just_iron and player.velocity.length() < 6.5:
		var near_idx3: int = find_nearest_active_ball(p_pos, 2.10, true)
		if near_idx3 >= 0:
			enter_aim_freeze(near_idx3, false, true)
			return


## 将 eevo_player D-60 吞入的 Boss 星玉弹无缝升级为本厅专属 1.3s 2 次反库瞄准！
func _promote_swallowed_orb_to_aim_freeze() -> void:
	var init_dir: Vector3 = player._get_swallow_aim_dir()
	var lb_held: bool = Input.is_action_pressed(&"bell_tuck")
	player._clear_swallow_state()
	# 若场上有银白母球，直接用这股星玉力驱动母球 2 次反库瞄准；否则原地重新放出星玉母球
	var cue_idx: int = find_cue_ball_index()
	if cue_idx < 0:
		_respawn_cue_ball(Vector2(player.global_position.x, player.global_position.y))
		cue_idx = find_cue_ball_index()
	elif balls[cue_idx]["in_pocket"]:
		_respawn_cue_ball(Vector2(player.global_position.x, player.global_position.y))
	else:
		# 把母球瞬移到主角手边并标为玩家所有，方便直接对着 2 次反库虚线一杆定乾坤
		balls[cue_idx]["pos"] = Vector2(
			clampf(player.global_position.x + init_dir.x * 0.9, TABLE_MIN_X + 0.6, TABLE_MAX_X - 0.6),
			clampf(player.global_position.y + init_dir.y * 0.9, TABLE_MIN_Y + 0.6, TABLE_MAX_Y - 0.6)
		)
		balls[cue_idx]["vel"] = Vector2.ZERO
		balls[cue_idx]["owned_by_player"] = true
	enter_aim_freeze(cue_idx, lb_held, false, Vector2(init_dir.x, init_dir.y))
	_show_toast("铛！接住星玉弹 → 真时停 1.3s + 2 次反库虚线瞄准！", Color(0.54, 0.98, 0.92))


## 进入真时停（Engine.time_scale = 0.0 · 真实墙钟 1.3s · 缩减金箭头 · 2 次反库虚线）
func enter_aim_freeze(ball_idx: int = 0, via_lb: bool = false, via_b: bool = false, override_dir: Vector2 = Vector2.ZERO) -> bool:
	if ball_idx < 0 or ball_idx >= balls.size() or balls[ball_idx]["in_pocket"]:
		return false
	aim_freeze_active = true
	aim_ball_idx = ball_idx
	aim_timer = AIM_FREEZE_DURATION
	aim_last_ticks_usec = Time.get_ticks_usec()
	aim_require_lb_release = via_lb
	aim_require_b_release = via_b

	var input_2d: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_down", &"move_up")
	if override_dir.length_squared() > 0.0225:
		aim_dir = override_dir.normalized()
	elif input_2d.length_squared() > 0.0225:
		aim_dir = input_2d.normalized()
	else:
		aim_dir = _compute_smart_default_aim(ball_idx)

	_aim_confirm_was_down.clear()
	for action in [&"attack", &"jump_glide", &"chime", &"dash_jet"]:
		_aim_confirm_was_down[action] = Input.is_action_pressed(action)

	Engine.time_scale = 0.0
	_refresh_aim_visuals()
	_play_jade_clack(0.35, 920.0)
	_refresh_player_hud()
	return true


## 以真实墙上时间推进瞄准（供 _process 和无头冒烟测试复用）
func tick_aim_freeze(raw_dt: float) -> void:
	if not aim_freeze_active:
		return
	var input_2d: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_down", &"move_up")
	if input_2d.length_squared() > 0.0225:
		aim_dir = input_2d.normalized()

	var release_fire: bool = false
	if aim_require_lb_release and not Input.is_action_pressed(&"bell_tuck"):
		release_fire = true
	if aim_require_b_release and not Input.is_action_pressed(&"iron_ball"):
		release_fire = true

	var fresh_confirm: bool = false
	for action in [&"attack", &"jump_glide", &"chime", &"dash_jet"]:
		var down: bool = Input.is_action_pressed(action)
		var was_down: bool = bool(_aim_confirm_was_down.get(action, false))
		if down and not was_down:
			fresh_confirm = true
		_aim_confirm_was_down[action] = down

	if raw_dt > 0.0:
		aim_timer = maxf(0.0, aim_timer - raw_dt)

	_refresh_aim_visuals()

	if release_fire or fresh_confirm or aim_timer <= 0.0:
		fire_aimed_shot()


## 结束真时停并击出当前瞄准球（owned_by_player = true！）
func fire_aimed_shot() -> void:
	if not aim_freeze_active:
		return
	var idx: int = aim_ball_idx
	var shot_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	_clear_aim_freeze()
	if idx >= 0 and idx < balls.size() and not balls[idx]["in_pocket"]:
		var spd: float = HEAVY_BREAK_SPEED if aim_require_b_release else AIM_SHOT_SPEED
		balls[idx]["vel"] = shot_dir * spd
		balls[idx]["owned_by_player"] = true
		shot_count += 1
		_play_jade_clack(0.95, 1180.0)
		_spawn_ring_burst(Vector3(balls[idx]["pos"].x, balls[idx]["pos"].y, 0.2), Color(1.0, 0.92, 0.36), 1.45, 0.22)
		_show_toast("嗒！出杆！", Color(0.98, 0.92, 0.42))
	aim_reentry_cd = 0.25


func _clear_aim_freeze() -> void:
	aim_freeze_active = false
	aim_timer = 0.0
	aim_require_lb_release = false
	aim_require_b_release = false
	Engine.time_scale = 1.0
	_hide_trajectory_visuals()


func get_aim_arrow_ratio() -> float:
	if not aim_freeze_active:
		return 0.0
	return clampf(aim_timer / maxf(0.01, AIM_FREEZE_DURATION), 0.0, 1.0)


## ── 核心解析算法：计算 2 次反库预测虚线轨迹（含撞球鬼球圆与目标球传球短虚线！）──
func compute_2_bounce_trajectory(start_pos: Vector2, dir: Vector2, ball_radius: float = CUE_RADIUS, ignore_ball_idx: int = -1, max_bounces: int = 2, max_total_len: float = MAX_TRAJ_LEN) -> Dictionary:
	var p: Vector2 = start_pos
	var d: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var pts: Array[Vector2] = [p]
	var bounce_pts: Array[Vector2] = []
	var bounces: int = 0
	var rem_len: float = max_total_len
	var hit_ball_idx: int = -1
	var ghost_pos := Vector2.ZERO
	var target_dir := Vector2.ZERO
	var target_pts: Array[Vector2] = []
	var pocket_hit: int = -1

	var min_x: float = TABLE_MIN_X + ball_radius
	var max_x: float = TABLE_MAX_X - ball_radius
	var min_y: float = TABLE_MIN_Y + ball_radius
	var max_y: float = TABLE_MAX_Y - ball_radius

	for _seg in range(max_bounces + 1):
		if rem_len <= 0.05:
			break
		var best_t: float = rem_len
		var hit_kind: StringName = &"end" # &"end", &"wall_x", &"wall_y", &"ball", &"pocket"
		var hit_corner_y: bool = false
		var found_ball: int = -1

		# 1. 检测 4 面实体库边碰撞 t
		if d.x < -0.0001:
			var tx: float = (min_x - p.x) / d.x
			if tx >= 0.001 and tx < best_t:
				best_t = tx
				hit_kind = &"wall_x"
		elif d.x > 0.0001:
			var tx2: float = (max_x - p.x) / d.x
			if tx2 >= 0.001 and tx2 < best_t:
				best_t = tx2
				hit_kind = &"wall_x"

		if d.y < -0.0001:
			var ty: float = (min_y - p.y) / d.y
			if ty >= 0.001:
				if absf(ty - best_t) <= 0.002 and hit_kind == &"wall_x":
					hit_corner_y = true
				elif ty < best_t:
					best_t = ty
					hit_kind = &"wall_y"
		elif d.y > 0.0001:
			var ty2: float = (max_y - p.y) / d.y
			if ty2 >= 0.001:
				if absf(ty2 - best_t) <= 0.002 and hit_kind == &"wall_x":
					hit_corner_y = true
				elif ty2 < best_t:
					best_t = ty2
					hit_kind = &"wall_y"

		# 2. 检测直接落袋
		for pk_i in range(POCKET_POSITIONS.size()):
			var tp: float = _ray_circle_t(p, d, POCKET_POSITIONS[pk_i], POCKET_CAPTURE_RADIUS * 0.72)
			if tp >= 0.001 and tp < best_t:
				best_t = tp
				hit_kind = &"pocket"
				pocket_hit = pk_i

		# 3. 检测撞击其它在台球（若比库边更近则停在鬼球接触点并画出目标球传球虚线！）
		for bi in range(balls.size()):
			if bi == ignore_ball_idx or balls[bi]["in_pocket"]:
				continue
			var combined_r: float = ball_radius + float(balls[bi]["radius"])
			var tb: float = _ray_circle_t(p, d, balls[bi]["pos"], combined_r)
			if tb >= 0.001 and tb < best_t:
				best_t = tb
				hit_kind = &"ball"
				found_ball = bi

		var next_p: Vector2 = p + d * best_t
		pts.append(next_p)
		rem_len -= best_t

		if hit_kind == &"pocket":
			break
		if hit_kind == &"ball" and found_ball >= 0:
			hit_ball_idx = found_ball
			ghost_pos = next_p
			var target_pos: Vector2 = balls[found_ball]["pos"]
			target_dir = (target_pos - ghost_pos).normalized() if (target_pos - ghost_pos).length_squared() > 0.0001 else d
			target_pts = _trace_simple_target_ray(target_pos, target_dir, float(balls[found_ball]["radius"]), 7.5)
			break
		if hit_kind == &"wall_x" or hit_kind == &"wall_y":
			if bounces >= max_bounces:
				break
			bounces += 1
			bounce_pts.append(next_p)
			if hit_kind == &"wall_x":
				d.x = -d.x
				if hit_corner_y:
					d.y = -d.y
			else:
				d.y = -d.y
			p = next_p + d * 0.008
		else:
			break

	return {
		"points": pts,
		"bounce_count": bounces,
		"bounce_points": bounce_pts,
		"hit_ball_idx": hit_ball_idx,
		"ghost_pos": ghost_pos,
		"target_dir": target_dir,
		"target_ray_points": target_pts,
		"pocket_idx": pocket_hit,
	}


func _trace_simple_target_ray(start_pos: Vector2, dir: Vector2, radius: float, max_len: float) -> Array[Vector2]:
	var pts: Array[Vector2] = [start_pos]
	var min_x: float = TABLE_MIN_X + radius
	var max_x: float = TABLE_MAX_X - radius
	var min_y: float = TABLE_MIN_Y + radius
	var max_y: float = TABLE_MAX_Y - radius
	var p: Vector2 = start_pos
	var d: Vector2 = dir.normalized()
	var best_t: float = max_len
	if d.x < -0.0001:
		best_t = minf(best_t, (min_x - p.x) / d.x)
	elif d.x > 0.0001:
		best_t = minf(best_t, (max_x - p.x) / d.x)
	if d.y < -0.0001:
		best_t = minf(best_t, (min_y - p.y) / d.y)
	elif d.y > 0.0001:
		best_t = minf(best_t, (max_y - p.y) / d.y)
	pts.append(p + d * maxf(0.2, best_t))
	return pts


func _ray_circle_t(origin: Vector2, dir: Vector2, center: Vector2, radius: float) -> float:
	var oc: Vector2 = origin - center
	var b: float = oc.dot(dir)
	var c: float = oc.dot(oc) - radius * radius
	if c <= 0.0:
		return -1.0
	var disc: float = b * b - c
	if disc < 0.0:
		return -1.0
	var t: float = -b - sqrt(disc)
	return t if t >= 0.001 else -1.0


## ── 纯解析 2D 多子步弹性圆碰撞 + 6 口星渊球袋结算 ──
func _step_billiards_physics(delta: float) -> void:
	if balls.is_empty():
		return
	var max_spd: float = 0.0
	for b in balls:
		if not b["in_pocket"]:
			max_spd = maxf(max_spd, (b["vel"] as Vector2).length())

	var substeps: int = clampi(int(ceilf(max_spd * delta / 0.14)), 1, 8)
	var sub_dt: float = delta / float(substeps)
	var pull_mult: float = VORTEX_PULL_MULT if vortex_timer > 0.0 else 1.0
	var pocketed_queue: Array[Dictionary] = []

	for _s in range(substeps):
		# 1. 位移 + 星渊球袋边缘柔和吸力 + 库边弹性反弹
		for bi in range(balls.size()):
			var b: Dictionary = balls[bi]
			if b["in_pocket"]:
				continue
			var pos: Vector2 = b["pos"]
			var vel: Vector2 = b["vel"]
			var r: float = float(b["radius"])

			pos += vel * sub_dt

			# 星渊袋口柔和引导力（只在滚过袋口或已非常贴近时才微吸，防静止球乱飘）
			var capture_r: float = POCKET_CAPTURE_RADIUS * (1.25 if vortex_timer > 0.0 else 1.0)
			var pull_r: float = POCKET_PULL_RADIUS * pull_mult
			var dropped_pk: int = -1
			for pk_i in range(POCKET_POSITIONS.size()):
				var pk: Vector2 = POCKET_POSITIONS[pk_i]
				var to_pk: Vector2 = pk - pos
				var dist: float = to_pk.length()
				if dist <= capture_r:
					dropped_pk = pk_i
					break
				elif dist <= pull_r and (vel.length() > 0.55 or vortex_timer > 0.0 or dist <= capture_r + 0.18):
					var strength: float = (1.0 - dist / pull_r) * (24.0 if vortex_timer > 0.0 else 9.5)
					vel += to_pk.normalized() * strength * sub_dt

			if dropped_pk >= 0:
				b["pos"] = POCKET_POSITIONS[dropped_pk]
				b["vel"] = Vector2.ZERO
				b["in_pocket"] = true
				pocketed_queue.append({"idx": bi, "pocket": dropped_pk})
				continue

			# 四面实体黄铜库边弹性反射（绝对零穿墙！）
			var bounced_wall: bool = false
			var impact_spd: float = 0.0
			if pos.x < TABLE_MIN_X + r:
				pos.x = TABLE_MIN_X + r
				if vel.x < 0.0:
					impact_spd = maxf(impact_spd, absf(vel.x))
					vel.x = -vel.x * WALL_RESTITUTION
					bounced_wall = true
			elif pos.x > TABLE_MAX_X - r:
				pos.x = TABLE_MAX_X - r
				if vel.x > 0.0:
					impact_spd = maxf(impact_spd, absf(vel.x))
					vel.x = -vel.x * WALL_RESTITUTION
					bounced_wall = true
			if pos.y < TABLE_MIN_Y + r:
				pos.y = TABLE_MIN_Y + r
				if vel.y < 0.0:
					impact_spd = maxf(impact_spd, absf(vel.y))
					vel.y = -vel.y * WALL_RESTITUTION
					bounced_wall = true
			elif pos.y > TABLE_MAX_Y - r:
				pos.y = TABLE_MAX_Y - r
				if vel.y > 0.0:
					impact_spd = maxf(impact_spd, absf(vel.y))
					vel.y = -vel.y * WALL_RESTITUTION
					bounced_wall = true

			if bounced_wall and impact_spd > 2.2 and _clack_sound_cd <= 0.0:
				_clack_sound_cd = 0.045
				_play_jade_clack(clampf(impact_spd / 22.0, 0.20, 0.72), 420.0)

			b["pos"] = pos
			b["vel"] = vel

		# 2. 两两球之间纯解析 2D 弹性碰撞 + 玩家归属链式传递！
		for i in range(balls.size()):
			var a: Dictionary = balls[i]
			if a["in_pocket"]:
				continue
			for j in range(i + 1, balls.size()):
				var b2: Dictionary = balls[j]
				if b2["in_pocket"]:
					continue
				var pa: Vector2 = a["pos"]
				var pb: Vector2 = b2["pos"]
				var delta_p: Vector2 = pb - pa
				var dist: float = delta_p.length()
				var min_d: float = float(a["radius"]) + float(b2["radius"])
				if dist >= min_d:
					continue
				var n: Vector2 = delta_p / dist if dist > 0.0001 else Vector2.RIGHT
				var overlap: float = min_d - dist
				pa -= n * (overlap * 0.505)
				pb += n * (overlap * 0.505)

				var va: Vector2 = a["vel"]
				var vb: Vector2 = b2["vel"]
				var rel_vn: float = (vb - va).dot(n)
				if rel_vn < 0.0:
					var inv_ma: float = 1.0 / float(a["mass"])
					var inv_mb: float = 1.0 / float(b2["mass"])
					var impulse: float = -(1.0 + BALL_RESTITUTION) * rel_vn / (inv_ma + inv_mb)
					va -= n * (impulse * inv_ma)
					vb += n * (impulse * inv_mb)
					# 链式归属传递：玩家打出的母球撞开彩球再传黑 8，整串皆有效！
					if bool(a["owned_by_player"]) or bool(b2["owned_by_player"]):
						a["owned_by_player"] = true
						b2["owned_by_player"] = true
					if absf(rel_vn) > 1.2 and _clack_sound_cd <= 0.0:
						_clack_sound_cd = 0.032
						_play_jade_clack(clampf(absf(rel_vn) / 18.0, 0.25, 0.92), randf_range(1280.0, 1520.0))

				a["pos"] = pa
				a["vel"] = va
				b2["pos"] = pb
				b2["vel"] = vb

	# 3. 真空柔和阻力（让球优雅长滑再缓缓停定）
	var drag_factor: float = exp(-ZERO_G_DRAG * delta)
	for b in balls:
		if b["in_pocket"]:
			continue
		var v: Vector2 = b["vel"]
		v *= drag_factor
		if v.length() < STOP_SPEED_EPS:
			v = Vector2.ZERO
		b["vel"] = v

	# 4. 依次结算本帧入袋球！
	for item in pocketed_queue:
		_on_ball_pocketed(int(item["idx"]), int(item["pocket"]))


## ── 玩家高速黑铁球 / 冲刺撞击台球（把 eevo 自己当作重母球！）──
func _resolve_player_ball_collisions() -> void:
	if player == null or not is_instance_valid(player):
		return
	var p_pos := Vector2(player.global_position.x, player.global_position.y)
	var p_vel := Vector2(player.velocity.x, player.velocity.y)
	var is_iron: bool = player.current_state == EevoPlayer.MoveState.IRON_BALL or player.current_state == EevoPlayer.MoveState.IRON_JET
	var p_rad: float = 0.48 if is_iron else 0.36
	var p_spd: float = p_vel.length()

	for b in balls:
		if b["in_pocket"]:
			continue
		var diff: Vector2 = (b["pos"] as Vector2) - p_pos
		var dist: float = diff.length()
		var min_d: float = p_rad + float(b["radius"])
		if dist >= min_d:
			continue
		var n: Vector2 = diff / dist if dist > 0.0001 else Vector2.RIGHT
		if is_iron and p_spd >= 5.5:
			var launch_spd: float = clampf(p_spd * 1.45, 18.0, 28.5)
			b["vel"] = n * launch_spd
			b["owned_by_player"] = true
			b["pos"] = p_pos + n * (min_d + 0.06)
			player.velocity = Vector3(-n.x * 3.5, -n.y * 3.5, 0.0)
			_play_jade_clack(0.95, 1080.0)
			_spawn_ring_burst(Vector3(b["pos"].x, b["pos"].y, 0.2), Color(1.0, 0.84, 0.28), 1.35, 0.20)
		elif p_spd > 2.2:
			b["vel"] = (b["vel"] as Vector2) + n * minf(p_spd * 0.85, 8.5)
			b["owned_by_player"] = true
			b["pos"] = p_pos + n * (min_d + 0.02)

	# 友好提醒：主角碰到球袋只轻微闪光弹开，绝不吸死！（D-40）
	if _pocket_cd_player <= 0.0:
		for pk in POCKET_POSITIONS:
			if p_pos.distance_to(pk) <= 0.72:
				_pocket_cd_player = 0.85
				_spawn_ring_burst(Vector3(pk.x, pk.y, 0.2), Color(0.68, 0.56, 0.98), 1.1, 0.28)
				break


## ── 球落袋结算（彩玉 8 / 连袋暴击 12 / 误进黑 8 归位 / 解锁黑 8 = 20 HP！）──
func _on_ball_pocketed(ball_idx: int, pocket_idx: int) -> void:
	if ball_idx < 0 or ball_idx >= balls.size():
		return
	var b: Dictionary = balls[ball_idx]
	var pk_pos: Vector2 = POCKET_POSITIONS[clampi(pocket_idx, 0, POCKET_POSITIONS.size() - 1)]
	var kind: StringName = b["kind"]
	var owned: bool = bool(b["owned_by_player"])

	_play_pocket_swallow(combo_count)

	if kind == &"cue":
		_spawn_ring_burst(Vector3(pk_pos.x, pk_pos.y, 0.2), Color(0.86, 0.94, 1.0), 1.5, 0.30)
		_respawn_cue_ball(CUE_HOME_POS)
		_show_toast("银白母球洗袋，已温柔归位（无扣血！）", Color(0.76, 0.90, 0.98))
		return

	if kind == &"color":
		# D-68 防挂机自杀：非玩家推动进袋的彩球安全弹回台面
		if not owned:
			_respawn_ball_clear(ball_idx, b["home_pos"])
			_show_toast("司球翁自己进的彩球已归位（不扣 Boss 血）", Color(0.76, 0.84, 0.88))
			return

		color_balls_pocketed += 1
		var is_combo: bool = combo_timer > 0.0
		var dmg: int = BossBilliards.COLOR_COMBO_DMG if is_combo else BossBilliards.COLOR_BALL_DMG
		combo_timer = COMBO_WINDOW
		combo_count += 1
		last_pocket_damage = dmg

		_spawn_ring_burst(Vector3(pk_pos.x, pk_pos.y, 0.25), Color(1.0, 0.88, 0.34) if is_combo else (b["color"] as Color), 2.1 if is_combo else 1.7, 0.36)
		if b["node"] != null:
			(b["node"] as Node3D).visible = false

		# 回满普通蓝 + +1 爆槽！
		if player != null:
			player.normal_energy = player.max_normal_energy
			player.energy_exhausted = false
			player.gain_overcharge(1)
			player.stats_changed.emit()

		var dealt: int = 0
		if boss != null and not boss.is_defeated:
			dealt = boss.apply_damage_with_phase_lock(dmg, &"billiards_combo" if is_combo else &"billiards_ball")

		if audio_chime != null:
			audio_chime.play_bumper_pentatonic(mini(9, combo_count + 1))

		if is_combo:
			_show_toast("连袋暴击 ×%d！-%d HP · 满蓝 +1 爆槽！" % [combo_count, dealt], Color(1.0, 0.90, 0.28))
		else:
			_show_toast("彩玉入袋！-%d HP · 满蓝 +1 爆槽！" % dealt, Color(0.42, 0.98, 0.84))

		_check_black8_unlock()
		_refresh_boss_hud()
		return

	if kind == &"black8":
		if not black8_unlocked or remaining_color_balls() > 0:
			# D-31：未清彩球误进黑 8 仅重置黑 8，绝不罚死扣血！
			black8_foul_resets += 1
			_spawn_ring_burst(Vector3(pk_pos.x, pk_pos.y, 0.2), Color(0.48, 0.88, 1.0), 1.6, 0.34)
			_respawn_ball_clear(ball_idx, BLACK8_CENTER_SPOT)
			_show_toast("彩球未清！黑 8 已温柔归位（无惩罚！）", Color(0.62, 0.90, 1.0))
			return

		if not owned:
			_respawn_ball_clear(ball_idx, BLACK8_CENTER_SPOT)
			return

		# 压轴黑 8 核爆清台 -> 20 HP！
		last_black8_damage = BossBilliards.BLACK8_DMG
		if b["node"] != null:
			(b["node"] as Node3D).visible = false
		_spawn_ring_burst(Vector3(pk_pos.x, pk_pos.y, 0.3), Color(1.0, 0.90, 0.24), 4.6, 0.56)
		if player != null:
			player.normal_energy = player.max_normal_energy
			player.energy_exhausted = false
			player.gain_overcharge(1)
			player.stats_changed.emit()

		var dealt8: int = 0
		if boss != null and not boss.is_defeated:
			dealt8 = boss.apply_damage_with_phase_lock(BossBilliards.BLACK8_DMG, &"black8")

		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()
			audio_chime.play_jackpot_chime()
		_on_camera_shake(0.42, 0.28)
		_on_hitstop(0.08)
		_show_toast("黑 8 核爆清台！！-%d HP！！" % dealt8, Color(1.0, 0.92, 0.26))
		_refresh_boss_hud()


## 公开供冒烟测试调用：强制验证入袋结算逻辑
func force_pocket_ball(ball_idx: int, pocket_idx: int = 2) -> void:
	if ball_idx < 0 or ball_idx >= balls.size() or balls[ball_idx]["in_pocket"]:
		return
	balls[ball_idx]["in_pocket"] = true
	balls[ball_idx]["vel"] = Vector2.ZERO
	_on_ball_pocketed(ball_idx, pocket_idx)


func remaining_color_balls() -> int:
	var count: int = 0
	for b in balls:
		if b["kind"] == &"color" and not b["in_pocket"]:
			count += 1
	return count


func find_cue_ball_index() -> int:
	for i in range(balls.size()):
		if balls[i]["kind"] == &"cue":
			return i
	return -1


func find_black8_index() -> int:
	for i in range(balls.size()):
		if balls[i]["kind"] == &"black8":
			return i
	return -1


func find_nearest_active_ball(pos: Vector2, max_dist: float, prefer_cue: bool = true) -> int:
	var best_idx: int = -1
	var best_score: float = INF
	for i in range(balls.size()):
		if balls[i]["in_pocket"]:
			continue
		var d: float = pos.distance_to(balls[i]["pos"])
		if d > max_dist:
			continue
		var score: float = d - (0.35 if prefer_cue and balls[i]["kind"] == &"cue" else 0.0)
		if score < best_score:
			best_score = score
			best_idx = i
	return best_idx


func _check_black8_unlock() -> void:
	if remaining_color_balls() == 0:
		if not black8_unlocked:
			black8_unlocked = true
			var b8_idx: int = find_black8_index()
			if b8_idx >= 0 and not balls[b8_idx]["in_pocket"]:
				_spawn_ring_burst(Vector3(balls[b8_idx]["pos"].x, balls[b8_idx]["pos"].y, 0.28), Color(1.0, 0.88, 0.26), 2.8, 0.45)
			if audio_chime != null:
				audio_chime.play_save_bell()
			_show_toast("彩玉全清！压轴黑 8 亮金解锁 → 打入任意袋 20 HP 核爆清台！", Color(1.0, 0.90, 0.28))
		_update_black8_visual()


func _compute_smart_default_aim(ball_idx: int) -> Vector2:
	var origin: Vector2 = balls[ball_idx]["pos"]
	var target_idx: int = -1
	var best_d: float = INF
	var want_kind: StringName = &"black8" if black8_unlocked else &"color"
	for i in range(balls.size()):
		if i == ball_idx or balls[i]["in_pocket"]:
			continue
		if balls[ball_idx]["kind"] == &"cue":
			if balls[i]["kind"] != want_kind:
				continue
			var d: float = origin.distance_to(balls[i]["pos"])
			if d < best_d:
				best_d = d
				target_idx = i
	if target_idx >= 0:
		var dir: Vector2 = (balls[target_idx]["pos"] as Vector2) - origin
		if dir.length_squared() > 0.01:
			return dir.normalized()
	# 若瞄准的就是彩球/解锁黑 8，默认瞄向最近球袋！
	var best_pk: Vector2 = POCKET_POSITIONS[2]
	var best_pd: float = INF
	for pk in POCKET_POSITIONS:
		var pd: float = origin.distance_to(pk)
		if pd < best_pd:
			best_pd = pd
			best_pk = pk
	var to_pk: Vector2 = best_pk - origin
	return to_pk.normalized() if to_pk.length_squared() > 0.01 else Vector2.RIGHT


## ── P2 重摆残局 & 重钟破招发母球 ──
func _on_re_rack_requested(count: int) -> void:
	# 把黑 8 温柔送回台心重新加封，并补出 count (4) 颗全新彩玉球！
	black8_unlocked = false
	var placed: int = 0
	for i in range(balls.size()):
		if balls[i]["kind"] == &"color":
			if placed < count and placed < P2_RERACK_POSITIONS.size():
				var spot: Vector2 = P2_RERACK_POSITIONS[placed]
				balls[i]["in_pocket"] = false
				balls[i]["pos"] = _find_clear_spot(spot, float(balls[i]["radius"]), i)
				balls[i]["vel"] = Vector2.ZERO
				balls[i]["owned_by_player"] = false
				if balls[i]["node"] != null:
					(balls[i]["node"] as Node3D).visible = true
				_spawn_ring_burst(Vector3(balls[i]["pos"].x, balls[i]["pos"].y, 0.25), balls[i]["color"], 1.4, 0.36)
				placed += 1
			else:
				balls[i]["in_pocket"] = true
				if balls[i]["node"] != null:
					(balls[i]["node"] as Node3D).visible = false
	var b8_idx: int = find_black8_index()
	if b8_idx >= 0:
		_respawn_ball_clear(b8_idx, BLACK8_CENTER_SPOT)
	var cue_idx: int = find_cue_ball_index()
	if cue_idx >= 0 and balls[cue_idx]["in_pocket"]:
		_respawn_cue_ball(CUE_HOME_POS)
	_update_black8_visual()
	_refresh_boss_hud()


func _on_boss_heavy_arc_parried(launch_dir: Vector3) -> void:
	var cue_idx: int = find_cue_ball_index()
	if cue_idx < 0:
		return
	if balls[cue_idx]["in_pocket"]:
		_respawn_cue_ball(Vector2(player.global_position.x, player.global_position.y))
	var dir_2d := Vector2(launch_dir.x, launch_dir.y)
	# 优先略微偏向最近的在台彩玉球，确保一记重钟顶飞母球轰散满台！
	var cue_pos: Vector2 = balls[cue_idx]["pos"]
	var smart_dir: Vector2 = _compute_smart_default_aim(cue_idx)
	var final_dir: Vector2 = smart_dir if smart_dir.length_squared() > 0.01 else dir_2d.normalized()
	balls[cue_idx]["vel"] = final_dir * HEAVY_BREAK_SPEED
	balls[cue_idx]["owned_by_player"] = true
	shot_count += 1
	_play_jade_clack(1.0, 960.0)
	_spawn_ring_burst(Vector3(cue_pos.x, cue_pos.y, 0.25), Color(1.0, 0.84, 0.22), 2.3, 0.34)


## ── R 秒重打 / T 逃跑脱战（绝对恢复 Engine.time_scale = 1.0！）──
func full_retry_reset() -> void:
	_clear_aim_freeze()
	Engine.time_scale = 1.0
	combo_timer = 0.0
	combo_count = 0
	vortex_timer = 0.0
	color_balls_pocketed = 0
	black8_foul_resets = 0
	last_pocket_damage = 0
	last_black8_damage = 0
	shot_count = 0
	black8_unlocked = false
	aim_reentry_cd = 0.0
	_escape_grace_timer = 0.6
	for p in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		p.queue_free()
	if player != null:
		player.reset_for_playground(PLAYER_SPAWN_POS)
		player.gravity_strength = 0.0
		player.gravity_dir = Vector3.ZERO
	if boss != null:
		boss.force_retry_reset()
	_init_opening_rack()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已秒重置！72/72 P1 · 1+6+1 开局阵就位", Color(0.46, 0.96, 0.88))


func escape_reset() -> void:
	_clear_aim_freeze()
	Engine.time_scale = 1.0
	combo_timer = 0.0
	combo_count = 0
	_escape_grace_timer = 0.8
	for p in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		p.queue_free()
	if player != null:
		player.reset_for_playground(PLAYER_SPAWN_POS)
		player.gravity_strength = 0.0
		player.gravity_dir = Vector3.ZERO
	if boss != null:
		boss.on_escape_reset()
	_refresh_player_hud()
	_refresh_boss_hud()
	if boss != null and boss.permanently_defeated:
		_show_toast("已回满血（司球翁已致礼谢幕，不会复活）", Color(0.98, 0.94, 0.72))
	else:
		_show_toast("已从高位退门脱战并回满血（D-32）", Color(0.46, 0.96, 0.88))


func _on_escape_zone_entered(body: Node3D) -> void:
	if _escape_grace_timer > 0.0:
		return
	if body == player:
		escape_reset()


## ── 初始化开局球阵：1 母球 + 6 彩玉球 + 1 压轴黑 8 球 ──
func _init_opening_rack() -> void:
	for b in balls:
		if b.get("node") != null and is_instance_valid(b["node"]):
			(b["node"] as Node3D).queue_free()
	balls.clear()
	black8_unlocked = false

	# 0: 银白母球
	_add_ball(&"cue", CUE_HOME_POS, CUE_RADIUS, Color(0.94, 0.97, 1.0), 1.0)
	# 1..6: 6 颗彩玉球
	for spec in P1_COLOR_BALL_SPECS:
		_add_ball(&"color", spec["pos"], COLOR_RADIUS, spec["color"], 1.0)
	# 7: 压轴黑 8 球
	_add_ball(&"black8", BLACK8_HOME_POS, BLACK8_RADIUS, Color(0.08, 0.09, 0.12), 1.0)
	_update_black8_visual()


func _add_ball(kind: StringName, pos: Vector2, radius: float, col: Color, mass: float) -> void:
	var root := Node3D.new()
	root.name = "Ball_%s_%d" % [String(kind), balls.size()]
	root.position = Vector3(pos.x, pos.y, 0.0)
	if balls_root != null:
		balls_root.add_child(root)

	var sph_inst := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 24
	sph.rings = 14
	sph_inst.mesh = sph

	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.14 if kind != &"cue" else 0.10
	mat.metallic = 0.18 if kind == &"cue" else 0.10
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 0.28 if kind != &"black8" else 0.08
	sph_inst.set_surface_override_material(0, mat)
	root.add_child(sph_inst)

	# 玩家归属青白尾迹环（owned_by_player 时亮起，一眼符合 D-68！）
	var aura := MeshInstance3D.new()
	var at := TorusMesh.new()
	at.inner_radius = radius + 0.06
	at.outer_radius = radius + 0.13
	at.rings = 24
	at.ring_segments = 8
	aura.mesh = at
	aura.rotation.x = PI * 0.5
	var aura_mat := StandardMaterial3D.new()
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.albedo_color = Color(0.46, 0.98, 0.94, 0.85)
	aura.set_surface_override_material(0, aura_mat)
	aura.visible = false
	root.add_child(aura)

	var lock_shell: MeshInstance3D = null
	if kind == &"black8":
		# 压轴黑 8 醒目象牙「8」字环 + 未解锁时的青白防爆膜
		var badge := Label3D.new()
		badge.text = "8"
		badge.font_size = 44
		badge.pixel_size = 0.011
		badge.position = Vector3(0.0, 0.0, radius + 0.05)
		badge.modulate = Color(0.98, 0.96, 0.90)
		badge.outline_size = 5
		badge.outline_modulate = Color(0.04, 0.04, 0.06, 0.95)
		badge.no_depth_test = true
		root.add_child(badge)

		lock_shell = MeshInstance3D.new()
		var ls_t := TorusMesh.new()
		ls_t.inner_radius = radius + 0.16
		ls_t.outer_radius = radius + 0.25
		ls_t.rings = 28
		ls_t.ring_segments = 8
		lock_shell.mesh = ls_t
		lock_shell.rotation.x = PI * 0.5
		var ls_mat := StandardMaterial3D.new()
		ls_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ls_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ls_mat.albedo_color = Color(0.68, 0.92, 1.0, 0.78)
		lock_shell.set_surface_override_material(0, ls_mat)
		root.add_child(lock_shell)

	balls.append({
		"id": balls.size(),
		"kind": kind,
		"color": col,
		"radius": radius,
		"pos": pos,
		"home_pos": pos,
		"vel": Vector2.ZERO,
		"mass": mass,
		"in_pocket": false,
		"owned_by_player": false,
		"node": root,
		"mat": mat,
		"aura_ring": aura,
		"lock_shell": lock_shell,
	})


func _respawn_cue_ball(spot: Vector2) -> void:
	var cue_idx: int = find_cue_ball_index()
	if cue_idx < 0:
		return
	_respawn_ball_clear(cue_idx, spot)


func _respawn_ball_clear(idx: int, spot: Vector2) -> void:
	if idx < 0 or idx >= balls.size():
		return
	balls[idx]["in_pocket"] = false
	balls[idx]["vel"] = Vector2.ZERO
	balls[idx]["owned_by_player"] = false
	balls[idx]["pos"] = _find_clear_spot(spot, float(balls[idx]["radius"]), idx)
	if balls[idx]["node"] != null:
		(balls[idx]["node"] as Node3D).visible = true
		(balls[idx]["node"] as Node3D).position = Vector3(balls[idx]["pos"].x, balls[idx]["pos"].y, 0.0)


func _find_clear_spot(desired: Vector2, radius: float, ignore_idx: int) -> Vector2:
	var candidate: Vector2 = desired
	for attempt in range(16):
		var ok: bool = true
		for i in range(balls.size()):
			if i == ignore_idx or balls[i]["in_pocket"]:
				continue
			if candidate.distance_to(balls[i]["pos"]) < radius + float(balls[i]["radius"]) + 0.14:
				ok = false
				break
		if ok:
			return Vector2(
				clampf(candidate.x, TABLE_MIN_X + radius + 0.5, TABLE_MAX_X - radius - 0.5),
				clampf(candidate.y, TABLE_MIN_Y + radius + 0.5, TABLE_MAX_Y - radius - 0.5)
			)
		var ang: float = float(attempt) * 0.9
		candidate = desired + Vector2(cos(ang), sin(ang)) * (0.95 + float(attempt) * 0.18)
	return desired


func _update_ball_meshes(delta: float) -> void:
	var defeated_orbit: bool = boss != null and boss.is_defeated
	for i in range(balls.size()):
		var b: Dictionary = balls[i]
		var n: Node3D = b["node"]
		if n == null:
			continue
		if b["in_pocket"]:
			n.visible = false
			continue
		n.visible = true
		if defeated_orbit and b["kind"] == &"color":
			# 温柔谢幕：剩余彩球缓缓绕台心像小太阳系般旋转
			var ang: float = _orbit_time * 0.45 + float(i) * 1.1
			var orbit_pos := Vector2(cos(ang) * 4.2, 7.0 + sin(ang) * 2.6)
			b["pos"] = (b["pos"] as Vector2).lerp(orbit_pos, minf(1.0, delta * 2.2))
		n.position = Vector3(b["pos"].x, b["pos"].y, 0.0)
		var aura: MeshInstance3D = b["aura_ring"]
		if aura != null:
			aura.visible = bool(b["owned_by_player"]) and (b["vel"] as Vector2).length() > 0.35
	_update_black8_visual()


func _update_black8_visual() -> void:
	var b8_idx: int = find_black8_index()
	if b8_idx < 0:
		return
	var b: Dictionary = balls[b8_idx]
	var ls: MeshInstance3D = b.get("lock_shell")
	var mat: StandardMaterial3D = b.get("mat")
	if ls != null:
		var ls_mat := ls.get_surface_override_material(0) as StandardMaterial3D
		if black8_unlocked:
			ls.scale = Vector3.ONE * (1.16 + 0.12 * sin(_orbit_time * 8.0))
			if ls_mat != null:
				ls_mat.albedo_color = Color(1.0, 0.88, 0.24, 0.96)
		else:
			ls.scale = Vector3.ONE
			if ls_mat != null:
				ls_mat.albedo_color = Color(0.68, 0.92, 1.0, 0.62)
	if mat != null:
		if black8_unlocked:
			mat.emission = Color(1.0, 0.80, 0.18)
			mat.emission_energy_multiplier = 1.65 + 0.45 * sin(_orbit_time * 8.0)
		else:
			mat.emission = Color(0.18, 0.22, 0.30)
			mat.emission_energy_multiplier = 0.08


## ── 预分配极简几何视觉：星盘台面饰纹 + 6 星渊球袋 + 2 次反库虚线池 ──
func _build_table_decor() -> void:
	if table_decor_root == null:
		return
	var gold_line_mat := StandardMaterial3D.new()
	gold_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gold_line_mat.albedo_color = Color(0.86, 0.72, 0.38, 0.28)

	# 优雅同心星盘刻环（零干扰、极简博物馆质感）
	for r in [2.4, 4.8, 6.2]:
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = r - 0.03
		t.outer_radius = r + 0.03
		t.rings = 64
		t.ring_segments = 6
		ring.mesh = t
		ring.position = Vector3(0.0, 7.0, -1.6)
		ring.rotation.x = PI * 0.5
		ring.set_surface_override_material(0, gold_line_mat)
		table_decor_root.add_child(ring)

	# 水平/垂直极淡开球基准线
	var baulk := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(0.045, 13.6, 0.02)
	baulk.mesh = b_box
	baulk.position = Vector3(-7.4, 7.0, -1.58)
	baulk.set_surface_override_material(0, gold_line_mat)
	table_decor_root.add_child(baulk)

	var mid_h := MeshInstance3D.new()
	var mh_box := BoxMesh.new()
	mh_box.size = Vector3(25.6, 0.035, 0.02)
	mid_h.mesh = mh_box
	mid_h.position = Vector3(0.0, 7.0, -1.58)
	mid_h.set_surface_override_material(0, gold_line_mat)
	table_decor_root.add_child(mid_h)

	# 羊脂白细内库饰边条（100% 弹性读感！）
	var ivory_mat := StandardMaterial3D.new()
	ivory_mat.albedo_color = Color(0.92, 0.90, 0.82)
	ivory_mat.roughness = 0.25
	ivory_mat.emission_enabled = true
	ivory_mat.emission = Color(0.86, 0.84, 0.72)
	ivory_mat.emission_energy_multiplier = 0.16

	for spec in [
		{"pos": Vector3(0.0, 14.06, 0.05), "size": Vector3(26.2, 0.14, 0.8)},
		{"pos": Vector3(0.0, -0.06, 0.05), "size": Vector3(26.2, 0.14, 0.8)},
		{"pos": Vector3(-13.06, 7.0, 0.05), "size": Vector3(0.14, 14.2, 0.8)},
		{"pos": Vector3(13.06, 7.0, 0.05), "size": Vector3(0.14, 14.2, 0.8)},
	]:
		var trim := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec["size"]
		trim.mesh = bm
		trim.position = spec["pos"]
		trim.set_surface_override_material(0, ivory_mat)
		table_decor_root.add_child(trim)


func _build_pockets_visuals() -> void:
	if pockets_root == null:
		return
	_pocket_rings.clear()

	var abyss_mat := StandardMaterial3D.new()
	abyss_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	abyss_mat.albedo_color = Color(0.015, 0.012, 0.032)

	var rim_mat := StandardMaterial3D.new()
	rim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rim_mat.albedo_color = Color(0.76, 0.56, 0.98, 0.82)

	var gold_lip_mat := StandardMaterial3D.new()
	gold_lip_mat.albedo_color = Color(0.90, 0.72, 0.32)
	gold_lip_mat.metallic = 0.85
	gold_lip_mat.roughness = 0.24

	for i in range(POCKET_POSITIONS.size()):
		var pk: Vector2 = POCKET_POSITIONS[i]
		var node := Node3D.new()
		node.name = "Pocket_%d" % i
		node.position = Vector3(pk.x, pk.y, -0.35)
		pockets_root.add_child(node)

		var hole := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.88
		cyl.bottom_radius = 0.88
		cyl.height = 0.28
		cyl.radial_segments = 24
		hole.mesh = cyl
		hole.rotation.x = PI * 0.5
		hole.set_surface_override_material(0, abyss_mat)
		node.add_child(hole)

		var lip := MeshInstance3D.new()
		var lt := TorusMesh.new()
		lt.inner_radius = 0.84
		lt.outer_radius = 0.98
		lt.rings = 28
		lt.ring_segments = 8
		lip.mesh = lt
		lip.rotation.x = PI * 0.5
		lip.position = Vector3(0.0, 0.0, 0.14)
		lip.set_surface_override_material(0, gold_lip_mat)
		node.add_child(lip)

		var spin_ring := MeshInstance3D.new()
		var st := TorusMesh.new()
		st.inner_radius = 0.56
		st.outer_radius = 0.66
		st.rings = 20
		st.ring_segments = 6
		spin_ring.mesh = st
		spin_ring.rotation.x = PI * 0.5
		spin_ring.position = Vector3(0.0, 0.0, 0.18)
		spin_ring.set_surface_override_material(0, rim_mat)
		node.add_child(spin_ring)
		_pocket_rings.append(spin_ring)


func _build_trajectory_pool() -> void:
	if trajectory_root == null:
		return
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.46, 0.09, 0.04)

	var cue_mat := StandardMaterial3D.new()
	cue_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cue_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cue_mat.albedo_color = Color(1.0, 0.92, 0.36, 0.92)

	var target_mat := StandardMaterial3D.new()
	target_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	target_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	target_mat.albedo_color = Color(0.88, 0.98, 0.96, 0.78)

	for _i in range(CUE_DASH_POOL):
		var d := MeshInstance3D.new()
		d.mesh = dash_mesh
		d.set_surface_override_material(0, cue_mat)
		d.visible = false
		trajectory_root.add_child(d)
		_cue_dash_pool.append(d)

	for _i in range(TARGET_DASH_POOL):
		var d2 := MeshInstance3D.new()
		d2.mesh = dash_mesh
		d2.set_surface_override_material(0, target_mat)
		d2.visible = false
		trajectory_root.add_child(d2)
		_target_dash_pool.append(d2)

	var m_mesh := TorusMesh.new()
	m_mesh.inner_radius = 0.20
	m_mesh.outer_radius = 0.28
	m_mesh.rings = 20
	m_mesh.ring_segments = 8
	for _i in range(2):
		var bm := MeshInstance3D.new()
		bm.mesh = m_mesh
		bm.rotation.x = PI * 0.5
		bm.set_surface_override_material(0, cue_mat)
		bm.visible = false
		trajectory_root.add_child(bm)
		_bounce_markers.append(bm)

	_ghost_ring = MeshInstance3D.new()
	var gt := TorusMesh.new()
	gt.inner_radius = 0.36
	gt.outer_radius = 0.44
	gt.rings = 24
	gt.ring_segments = 8
	_ghost_ring.mesh = gt
	_ghost_ring.rotation.x = PI * 0.5
	_ghost_ring.set_surface_override_material(0, target_mat)
	_ghost_ring.visible = false
	trajectory_root.add_child(_ghost_ring)

	# 缩减金箭头（对齐 D-60 / 轨道炮视觉语言！）
	_aim_arrow = Node3D.new()
	_aim_arrow.visible = false
	trajectory_root.add_child(_aim_arrow)
	_aim_arrow_mat = StandardMaterial3D.new()
	_aim_arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_arrow_mat.albedo_color = Color(1.0, 0.90, 0.28, 0.96)

	var shaft := MeshInstance3D.new()
	var s_bm := BoxMesh.new()
	s_bm.size = Vector3(1.55, 0.16, 0.06)
	shaft.mesh = s_bm
	shaft.position = Vector3(1.22, 0.0, 0.42)
	shaft.set_surface_override_material(0, _aim_arrow_mat)
	_aim_arrow.add_child(shaft)

	var tip := MeshInstance3D.new()
	var t_cm := CylinderMesh.new()
	t_cm.top_radius = 0.0
	t_cm.bottom_radius = 0.34
	t_cm.height = 0.58
	tip.mesh = t_cm
	tip.rotation = Vector3(0.0, 0.0, -PI * 0.5)
	tip.position = Vector3(2.16, 0.0, 0.42)
	tip.set_surface_override_material(0, _aim_arrow_mat)
	_aim_arrow.add_child(tip)


func _refresh_aim_visuals() -> void:
	if not aim_freeze_active or aim_ball_idx < 0 or aim_ball_idx >= balls.size():
		_hide_trajectory_visuals()
		return
	var b: Dictionary = balls[aim_ball_idx]
	var origin: Vector2 = b["pos"]
	var r: float = float(b["radius"])
	var ratio: float = get_aim_arrow_ratio()

	# 1. 更新线性缩短金箭头
	if _aim_arrow != null:
		_aim_arrow.visible = true
		_aim_arrow.position = Vector3(origin.x, origin.y, 0.35)
		_aim_arrow.rotation = Vector3(0.0, 0.0, atan2(aim_dir.y, aim_dir.x))
		_aim_arrow.scale = Vector3(maxf(0.08, ratio), lerpf(0.72, 1.0, ratio), 1.0)
	if _aim_arrow_mat != null:
		_aim_arrow_mat.albedo_color = Color(1.0, 0.32, 0.14, 0.98).lerp(Color(1.0, 0.92, 0.32, 0.96), ratio)

	# 2. 计算并绘制 2 次反库预测虚线 + 鬼球接触圈 + 目标球传球虚线！
	last_trajectory = compute_2_bounce_trajectory(origin, aim_dir, r, aim_ball_idx, 2, MAX_TRAJ_LEN)
	var pts: Array = last_trajectory["points"]
	_place_dashed_polyline(_cue_dash_pool, pts, 0.85, 0.32)

	var b_pts: Array = last_trajectory["bounce_points"]
	for i in range(_bounce_markers.size()):
		if i < b_pts.size():
			var bp: Vector2 = b_pts[i]
			_bounce_markers[i].visible = true
			_bounce_markers[i].position = Vector3(bp.x, bp.y, 0.32)
		else:
			_bounce_markers[i].visible = false

	if int(last_trajectory["hit_ball_idx"]) >= 0:
		var gp: Vector2 = last_trajectory["ghost_pos"]
		_ghost_ring.visible = true
		_ghost_ring.position = Vector3(gp.x, gp.y, 0.32)
		_place_dashed_polyline(_target_dash_pool, last_trajectory["target_ray_points"], 0.72, 0.32)
	else:
		_ghost_ring.visible = false
		for d in _target_dash_pool:
			d.visible = false


func _place_dashed_polyline(pool: Array[MeshInstance3D], pts: Array, step_spacing: float, z_pos: float) -> void:
	var used: int = 0
	for s in range(pts.size() - 1):
		var a: Vector2 = pts[s]
		var b: Vector2 = pts[s + 1]
		var seg: Vector2 = b - a
		var seg_len: float = seg.length()
		if seg_len < 0.1:
			continue
		var dir: Vector2 = seg / seg_len
		var ang: float = atan2(dir.y, dir.x)
		var dist: float = 0.55 if s == 0 else 0.35
		while dist < seg_len and used < pool.size():
			var mp: Vector2 = a + dir * dist
			var dash: MeshInstance3D = pool[used]
			dash.visible = true
			dash.position = Vector3(mp.x, mp.y, z_pos)
			dash.rotation = Vector3(0.0, 0.0, ang)
			used += 1
			dist += step_spacing
	for k in range(used, pool.size()):
		pool[k].visible = false


func _hide_trajectory_visuals() -> void:
	if _aim_arrow != null:
		_aim_arrow.visible = false
	if _ghost_ring != null:
		_ghost_ring.visible = false
	for d in _cue_dash_pool:
		d.visible = false
	for d2 in _target_dash_pool:
		d2.visible = false
	for bm in _bounce_markers:
		bm.visible = false


func _update_visuals(delta: float) -> void:
	for i in range(_pocket_rings.size()):
		_pocket_rings[i].rotation.y += (1.1 if vortex_timer <= 0.0 else 4.2) * delta * (1.0 if i % 2 == 0 else -1.0)
		var s: float = 1.45 if vortex_timer > 0.0 else (1.0 + 0.06 * sin(_orbit_time * 2.2 + float(i)))
		_pocket_rings[i].scale = Vector3(s, s, 1.0)


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var ratio: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_strength * ratio
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_strength * ratio
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or aim_freeze_active or (player != null and player.has_swallowed_projectile):
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_active = false
	if not aim_freeze_active and (player == null or not player.has_swallowed_projectile):
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(0.92, 0.96, 1.0, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.65, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _spawn_ring_burst(pos: Vector3, color: Color, target_radius: float, dur: float) -> void:
	var ring := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.78
	t.outer_radius = 0.96
	t.rings = 32
	t.ring_segments = 8
	ring.mesh = t
	ring.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.92)
	ring.set_surface_override_material(0, mat)
	add_child(ring)
	ring.position = pos
	ring.scale = Vector3(0.35, 0.35, 1.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(target_radius, target_radius, 1.0), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(ring.queue_free)


## ── 轻量玉球 ASMR 合成器（干爽清脆 *嗒!* / 低沉球袋 *咚—呜*）──
func _setup_jade_clack_audio() -> void:
	_clack_player = AudioStreamPlayer.new()
	_clack_player.volume_db = -3.0
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = MIX_RATE
	stream.buffer_length = 0.12
	_clack_player.stream = stream
	add_child(_clack_player)
	_clack_player.play()
	var pb := _clack_player.get_stream_playback()
	if pb is AudioStreamGeneratorPlayback:
		_clack_playback = pb as AudioStreamGeneratorPlayback


func _tick_jade_clack_audio() -> void:
	if _clack_playback == null:
		return
	var avail: int = _clack_playback.get_frames_available()
	if avail <= 0:
		return
	var frames := PackedVector2Array()
	frames.resize(avail)
	if _clack_voices.is_empty():
		for i in range(avail):
			frames[i] = Vector2.ZERO
		_clack_playback.push_buffer(frames)
		return
	var dt: float = 1.0 / MIX_RATE
	for i in range(avail):
		var s: float = 0.0
		var idx: int = _clack_voices.size() - 1
		while idx >= 0:
			var v: Dictionary = _clack_voices[idx]
			var t: float = float(v["t"]) + dt
			var dur: float = float(v["dur"])
			if t >= dur:
				_clack_voices.remove_at(idx)
				idx -= 1
				continue
			v["t"] = t
			var f: float = lerpf(float(v["f0"]), float(v["f1"]), t / dur)
			var ph: float = float(v["ph"]) + TAU * f * dt
			v["ph"] = ph
			var env: float = minf(1.0, t / 0.002) * exp(-t * float(v["decay"]))
			s += (sin(ph) * 0.72 + sin(ph * 2.38) * 0.28) * env * float(v["amp"])
			idx -= 1
		var c: float = clampf(s, -0.82, 0.82)
		frames[i] = Vector2(c, c)
	_clack_playback.push_buffer(frames)


func _play_jade_clack(amp: float, base_freq: float) -> void:
	if _clack_voices.size() >= 10:
		_clack_voices.remove_at(0)
	_clack_voices.append({
		"f0": base_freq,
		"f1": base_freq * 0.62,
		"t": 0.0,
		"dur": 0.075,
		"decay": 46.0,
		"amp": amp * 0.42,
		"ph": 0.0,
	})


func _play_pocket_swallow(step: int) -> void:
	var base: float = 196.0 + float(mini(step, 5)) * 28.0
	if _clack_voices.size() >= 10:
		_clack_voices.remove_at(0)
	_clack_voices.append({
		"f0": base * 1.4,
		"f1": base * 0.68,
		"t": 0.0,
		"dur": 0.34,
		"decay": 8.5,
		"amp": 0.38,
		"ph": 0.0,
	})
	_play_jade_clack(0.75, 1340.0 + float(mini(step, 4)) * 120.0)


## ── HUD 刷新与中文字体绑定 ──
func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(_new_phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	_refresh_boss_hud()


func _build_hp_pips() -> void:
	if hp_row == null:
		return
	for child in hp_row.get_children():
		if child is ColorRect:
			child.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 13)
		pip.color = Color(0.35, 0.96, 0.88)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_player_hud() -> void:
	if player == null:
		return
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.92, 0.35, 0.26) if i < player.hp else Color(0.22, 0.25, 0.32, 0.7)
	energy_bar.max_value = maxf(1.0, player.max_normal_energy)
	energy_bar.value = player.normal_energy
	energy_label.text = "%d" % int(roundf(player.normal_energy))
	overcharge_text.text = "爆槽 %.1f / %d" % [player.overcharge_energy / 100.0, player.overcharge_max]
	if aim_freeze_active:
		state_label.text = "状态：真时停 2 次反库瞄准（%.2fs · 松 LB / 按 X 出杆！）" % aim_timer
	else:
		state_label.text = "状态：0.0g 失重浮游 · " + player.get_state_label_text()


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	boss_hp_bar.max_value = boss.max_hp
	boss_hp_bar.value = boss.hp
	boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss.is_defeated:
		boss_phase_label.text = "✓ 清台谢幕"
		boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68))
	elif boss.phase == 2:
		boss_phase_label.text = "P2 · 残局重摆"
		boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.32))
	else:
		boss_phase_label.text = "P1 · 星盘开局"
		boss_phase_label.add_theme_color_override("font_color", Color(0.46, 0.96, 0.86))
	_refresh_meta_hud()


func _refresh_meta_hud() -> void:
	var left: int = remaining_color_balls()
	if balls_left_label != null:
		balls_left_label.text = "彩玉剩 %d 颗" % left
	if black8_label != null:
		if black8_unlocked:
			black8_label.text = "黑8 亮金解锁!(20伤)"
			black8_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.24))
		else:
			black8_label.text = "黑8 封锁(清彩球后解)"
			black8_label.add_theme_color_override("font_color", Color(0.68, 0.86, 0.94))
	if combo_label != null:
		if combo_timer > 0.0:
			combo_label.text = "连袋 ×%d (%.1fs · 12伤!)" % [combo_count, combo_timer]
			combo_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.28))
		else:
			combo_label.text = "杆数 %d" % shot_count
			combo_label.add_theme_color_override("font_color", Color(0.76, 0.90, 0.88))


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
