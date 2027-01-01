extends Node3D

## #1 Boss「双向弹球狂欢白盒」（F6）总控脚本
## 严格保留 F5 原版不动，方便玩家 F5 vs F6 直接对比手感！
##
## 最小 4 件套（Critic 定案）：
## 1. BossPinballBeetle (48 HP = 24+24 硬锁，光滑铜笠，高速重冲，轻火星弹，前 2 次慢镜教学)
## 2. 3 颗赤铜圆蘑菇撞柱（双向全弹，每球独立 0.15s 冷却，24~26m/s ±15° 随机，防水平死弹，单波上限 10）
## 3. 2 块底槽黄铜拨板（Y 走 flipper_override_active 0.15s 铜拨声，0.25s 拍击窗 28m/s 瞄大奖钟 +1.0s 封顶 5.0s；0.35s 自动 18m/s 兜底）+ 底中软弹簧垫
## 4. 1 口顶棚 JACKPOT 金钟（常开，4.0s 重装冷却，Boss 撞入 10 HP + 0.09s 顿帧 + 18 颗金屑 + 满蓝 +1 爆槽 + 6.0s 双倍狂热）

const CAM_BASE_POS := Vector3(0.0, 6.4, 21.5)
const CAM_FOLLOW_MAX: float = 0.6

const BUMPER_POSITIONS: Array[Vector3] = [
	Vector3(-4.8, 7.2, 0.0),
	Vector3(4.8, 7.2, 0.0),
	Vector3(0.0, 5.0, 0.0),
]
const BUMPER_RADIUS: float = 1.05
const BUMPER_COOLDOWN: float = 0.15
const BUMPER_WAVE_HIT_CAP: int = 10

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
const JACKPOT_DAMAGE: int = 10
const JACKPOT_HITSTOP: float = 0.09
const JACKPOT_PARTICLE_CAP: int = 18
const FEVER_DURATION: float = 6.0

const STUCK_TIME_LIMIT: float = 0.35
const STUCK_DISP_LIMIT: float = 0.25
const HALL_CENTER := Vector3(0.0, 5.5, 0.0)

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossPinballBeetle = $BossPinballBeetle
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D

@onready var bumper_root: Node3D = $PinballParts/Bumpers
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
@onready var fever_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/FeverLabel
@onready var jackpot_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/JackpotLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 机关运行态（供冒烟测试与 HUD 读取）
var bumper_hits_this_wave: int = 0
var jackpot_cooldown_timer: float = 0.0
var fever_timer: float = 0.0
var flipper_active_timer: float = 0.0
var flipper_slap_count: int = 0
var jackpot_hit_count: int = 0
var last_jackpot_particle_count: int = 0
var player_stuck_rescues: int = 0

var _bumper_nodes: Array[Node3D] = []
var _bumper_mats: Array[StandardMaterial3D] = []
var _bumper_player_cd: Array[float] = [0.0, 0.0, 0.0]
var _bumper_boss_cd: Array[float] = [0.0, 0.0, 0.0]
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
var _toast_timer: float = 0.0
var _quit_confirm_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.16
var _hitstop_active: bool = false
var _hp_pips: Array[ColorRect] = []
var _base_light_color: Color = Color(0.95, 0.96, 1.0)
var _base_light_energy: float = 1.18


func _ready() -> void:
	_apply_cjk_system_font()
	_build_hp_pips()
	_setup_bumper_refs()
	_setup_jackpot_mats()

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
	_show_toast("F6 弹球狂欢白盒：LB 轻弹 0 耗蓝 · B+LB 重钟爆飞 · Y 拍拨板 · R 秒重打", Color(0.35, 0.96, 1.0))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	_tick_arena_timers(delta)
	_check_bumpers(delta)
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
	for i in range(3):
		_bumper_player_cd[i] = maxf(0.0, _bumper_player_cd[i] - delta)
		_bumper_boss_cd[i] = maxf(0.0, _bumper_boss_cd[i] - delta)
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


## ── 1. 3 颗赤铜圆蘑菇撞柱（双向全弹）──
func compute_bumper_bounce_dir(raw_dir: Vector3, apply_random: bool = true) -> Vector3:
	var d := Vector3(raw_dir.x, raw_dir.y, 0.0)
	if d.length_squared() < 0.0001:
		d = Vector3(0.0, 1.0, 0.0)
	d = d.normalized()
	if apply_random:
		var jitter_rad: float = deg_to_rad(randf_range(-15.0, 15.0))
		d = d.rotated(Vector3.BACK, jitter_rad)
	# 防水平死弹：若 abs(dir.y) < 0.28，强制抬 dir.y 到 ±0.35
	if absf(d.y) < 0.28:
		var sign_y: float = signf(d.y)
		if absf(sign_y) < 0.01:
			sign_y = 1.0 if randf() >= 0.4 else -1.0
		d.y = sign_y * 0.35
	return d.normalized()


func _check_bumpers(_delta: float) -> void:
	var p_pos := Vector3(player.global_position.x, player.global_position.y, 0.0)
	var b_pos: Vector3 = boss.get_hit_center() if boss != null else Vector3(999.0, 999.0, 0.0)

	for i in range(BUMPER_POSITIONS.size()):
		var c: Vector3 = BUMPER_POSITIONS[i]
		# 主角撞柱（双向全弹）
		if _bumper_player_cd[i] <= 0.0 and player.current_state != EevoPlayer.MoveState.RESPAWN:
			var p_diff: Vector3 = p_pos - c
			p_diff.z = 0.0
			if p_diff.length() <= BUMPER_RADIUS + 0.48:
				apply_bumper_hit_to_player(i, p_diff)

		# Boss 撞柱（仅在弹球狂欢飞行时计伤弹飞，防止巡航误蹭）
		if boss != null and not boss.is_defeated and boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT and _bumper_boss_cd[i] <= 0.0:
			var b_diff: Vector3 = b_pos - c
			b_diff.z = 0.0
			if b_diff.length() <= BUMPER_RADIUS + BossPinballBeetle.PINBALL_RADIUS:
				apply_bumper_hit_to_boss(i, b_diff)


func apply_bumper_hit_to_player(idx: int, outward_dir: Vector3) -> bool:
	if idx < 0 or idx >= BUMPER_POSITIONS.size():
		return false
	if _bumper_player_cd[idx] > 0.0:
		return false
	_bumper_player_cd[idx] = BUMPER_COOLDOWN
	var dir: Vector3 = compute_bumper_bounce_dir(outward_dir, true)
	var spd: float = randf_range(24.0, 26.0) if player.is_pinball_rally_active() else 16.5
	player.velocity = dir * spd
	player.global_position = BUMPER_POSITIONS[idx] + outward_dir.normalized() * (BUMPER_RADIUS + 0.56)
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
	boss.set_pinball_velocity(dir * spd)
	var pushed: Vector3 = BUMPER_POSITIONS[idx] + outward_dir.normalized() * (BUMPER_RADIUS + BossPinballBeetle.PINBALL_RADIUS + 0.14)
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


## ── 2. 底槽双黄铜拨板（Y 隔空暴拍 0.25s 窗 + 0.35s 自动 18m/s 托起防死角）──
func trigger_flippers() -> void:
	flipper_active_timer = FLIPPER_ACTIVE_WINDOW
	_try_slap_balls_on_flippers()


func _check_flippers(delta: float) -> void:
	var p_in: bool = _is_point_in_flipper(player.global_position)
	var b_in: bool = boss != null and not boss.is_defeated and boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT and _is_point_in_flipper(boss.get_hit_center())

	if flipper_active_timer > 0.0:
		_try_slap_balls_on_flippers()

	# 没按 Y 时球压停在拨板上 0.35s 自动 18 m/s 温柔托起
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


## ── 3. 底中软弹簧垫（主角 vy=14.0 + +15 蓝；Boss 轻弹回场）──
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


## ── 4. 顶棚 JACKPOT 金钟（常开，4.0s 冷却，Boss 撞入 10 HP + 0.09s 顿帧 + 18 金屑 + 6.0s 双倍狂热）──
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
	fever_timer = FEVER_DURATION
	# 10 HP 巨伤（严守 24+24 硬锁）
	boss.apply_damage_with_phase_lock(JACKPOT_DAMAGE, &"jackpot")
	# 主角回满普通蓝（解力竭）+ +1 爆槽
	player.normal_energy = player.max_normal_energy
	player.energy_exhausted = false
	player.gain_overcharge(1)
	# 弹回大厅避免卡顶 arch
	if not boss.is_defeated and boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT:
		boss.set_pinball_velocity(Vector3(randf_range(-10.0, 10.0), -18.0, 0.0))
	if audio_chime != null:
		audio_chime.play_jackpot_chime()
	_on_hitstop(JACKPOT_HITSTOP)
	_on_camera_shake(0.45, 0.28)
	last_jackpot_particle_count = _spawn_jackpot_gold_flakes(JACKPOT_POS)
	_show_toast("JACKPOT！！10 HP 巨伤 · 满蓝 +1 爆槽 · 6s 撞柱双倍狂热！", Color(1.0, 0.90, 0.26))
	_refresh_meta_hud()
	return true


## 严格封顶 18 颗金屑粒子，防高速画面糊屏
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


## ── 5. 主角防卡死保底（0.35s 位移 < 0.25m → 18 m/s 弹出回厅心 (0, 5.5)）──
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


## ── 脱战（D-32）& R 秒重打 ──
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
	fever_timer = 0.0
	flipper_active_timer = 0.0
	flipper_slap_count = 0
	jackpot_hit_count = 0
	_flipper_rest_player = 0.0
	_flipper_rest_boss = 0.0
	player.reset_for_playground(Vector3(-7.6, 0.85, 0.0))
	player.flipper_override_active = true
	boss.force_retry_reset()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重打！48/48 HP 秒开（F5/F6 可随时对比手感）", Color(0.35, 0.96, 1.0))


func _clear_projectiles() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		node.queue_free()


## ── 视觉、镜头与 HUD ──
func _setup_bumper_refs() -> void:
	if bumper_root == null:
		return
	_bumper_nodes.clear()
	_bumper_mats.clear()
	for child in bumper_root.get_children():
		if child is Node3D:
			var n := child as Node3D
			_bumper_nodes.append(n)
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
	# 拨板挥拍旋转反馈
	var active_lift: float = 1.0 if flipper_active_timer > 0.0 else 0.0
	if flipper_l != null:
		flipper_l.rotation.z = lerp_angle(flipper_l.rotation.z, deg_to_rad(32.0 if active_lift > 0.5 else -18.0), minf(1.0, delta * 26.0))
	if flipper_r != null:
		flipper_r.rotation.z = lerp_angle(flipper_r.rotation.z, deg_to_rad(-32.0 if active_lift > 0.5 else 18.0), minf(1.0, delta * 26.0))

	# 狂热 6.0s 耀金氛围与撞柱双倍金光
	var in_fever: bool = fever_timer > 0.0
	for m in _bumper_mats:
		if in_fever:
			m.albedo_color = Color(1.0, 0.88, 0.24)
			m.emission = Color(1.0, 0.78, 0.16)
			m.emission_energy_multiplier = 2.6
		else:
			m.albedo_color = Color(0.86, 0.36, 0.18)
			m.emission = Color(0.95, 0.42, 0.16)
			m.emission_energy_multiplier = 0.65

	if hall_light != null:
		if in_fever:
			hall_light.light_color = hall_light.light_color.lerp(Color(1.0, 0.90, 0.56), minf(1.0, delta * 6.0))
			hall_light.light_energy = lerpf(hall_light.light_energy, 1.55, minf(1.0, delta * 6.0))
		else:
			hall_light.light_color = hall_light.light_color.lerp(_base_light_color, minf(1.0, delta * 4.0))
			hall_light.light_energy = lerpf(hall_light.light_energy, _base_light_energy, minf(1.0, delta * 4.0))

	# 大奖钟就绪/冷却指示
	if _jackpot_mat != null:
		if jackpot_cooldown_timer <= 0.0:
			_jackpot_mat.emission_energy_multiplier = 1.6 + 0.4 * sin(Time.get_ticks_msec() * 0.008)
		else:
			_jackpot_mat.emission_energy_multiplier = 0.22
	if _jackpot_ring_mat != null:
		_jackpot_ring_mat.albedo_color.a = 0.92 if jackpot_cooldown_timer <= 0.0 else 0.18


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
		else:
			jackpot_label.text = "金钟 就绪!"
			jackpot_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28))


func _show_toast(message: String, color: Color) -> void:
	if toast_label == null:
		return
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 2.8


func _apply_cjk_system_font() -> void:
	var sys_font := SystemFont.new()
	sys_font.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])
	var hud_node := get_node_or_null("HUD")
	if hud_node != null:
		_apply_font_recursive(hud_node, sys_font)
	for n in get_tree().get_nodes_in_group(&"cjk_label3d"):
		if n is Label3D:
			(n as Label3D).font = sys_font


func _apply_font_recursive(node: Node, font: Font) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", font)
	elif node is Button:
		(node as Button).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
