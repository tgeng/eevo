extends Node3D

## 14 · 音游大钟 Boss「断音巨钟」总控（v2 · 无 UI 音游轨道 · 小骊龙式“动作即音游”）
## 场地：32m × 18m 星空管风琴大厅（X ∈ [-16, 16], Y ∈ [0, 18]）
## - 彻底移除底部音游轨道 UI！一切节拍线索融进大钟蓄力、管风琴光束、程序合成音轨与物理声波。
## - 两侧墙面设绯红带刺谐振墙（x = ±15.45）：不顶风就被青白空气波一路推撞扣血并轻弹回安全区！
## - 四类真实 3D 全局物理声波（颜色 × 形状 × 声音一眼秒懂）：
##   1. &"air_wave"   （青白空气波）：不按 RB 会被狂暴气浪推撞刺墙；踩拍按 RB 迎风冲刺抵消推力 = 原地不动！(-5 HP)
##   2. &"floor_wave" （贴地金白波）：低矮地面涟漪波（小骊龙跳泉味），踩拍按 A 跳跃越过！(-3 HP)
##   3. &"gold_ring"  （暗金共鸣环）：扩散大圆环，光环碰到瞬间按 LB 轻弹反震回大钟！(-6 HP)
##   4. &"heavy_ring" （绯红重锤环）：钟口 D-83 双红激光蓄力 → B+LB 或 LB+RB 重破全 16 管齐亮！(-14/18/22 HP)
## - 低重力 0.25g（gravity_strength = 8.5）+ 常驻通电区（player.in_power_zone = true）
## - 零软锁保障：每 12 拍乐句结束后必进 2.8s BREATHE_OPEN 喘息降落期，X/J 挥鞭稳砍 3 HP/刀！

const HALL_MIN_X: float = -16.0
const HALL_MAX_X: float = 16.0
const HALL_HEIGHT: float = 18.0
const SPIKE_WALL_X: float = 14.75
const LOW_GRAVITY_STRENGTH: float = 8.5
const PLAYER_START_POS := Vector3(-6.8, 0.85, 0.0)
const ESCAPE_HOLD_DURATION: float = 0.60

const PIPE_COUNT: int = 16
const BPM_P1: float = 100.0
const BPM_P2: float = 116.0
const BEAT_DUR_P1: float = 60.0 / BPM_P1
const BEAT_DUR_P2: float = 60.0 / BPM_P2
const CHORD_UPGRADE_GRACE: float = 0.085
const PHRASE_BEATS: int = 12
const BREATHE_DURATION: float = 2.80
const SILENCE_DROP_DURATION: float = 0.50

# 物理声波扩散速度与判定厚度（宽容 Ori 手感）
const SPEED_AIR_P1: float = 10.5
const SPEED_AIR_P2: float = 12.2
const SPEED_FLOOR_P1: float = 9.4
const SPEED_FLOOR_P2: float = 11.2
const SPEED_GOLD_P1: float = 9.0
const SPEED_GOLD_P2: float = 10.6
const SPEED_HEAVY_P1: float = 8.4
const SPEED_HEAVY_P2: float = 9.8

const AIR_HIT_HALF_WIDTH: float = 1.65
const FLOOR_HIT_HALF_WIDTH: float = 1.15
const FLOOR_CLEAR_HEIGHT: float = 1.32
const RING_HIT_HALF_WIDTH: float = 2.05
const WAVE_MAX_RADIUS: float = 17.5

const WIND_PUSH_SPEED: float = 22.0
const WIND_PUSH_DURATION: float = 0.62
const WIND_BRACE_DURATION: float = 0.28
const SPIKE_COOLDOWN_DURATION: float = 0.65
const OPENING_DEMO_DURATION: float = 1.20

const MIX_RATE: float = 44100.0
const MUSIC_BUFFER_LEN: float = 0.12

# 12 拍动作乐句编排（先单一教学，再流畅连段，绝不无脑堆叠）
const PHRASE_CHART_P1: Dictionary = {
	0: &"floor_wave",
	2: &"air_wave",
	4: &"gold_ring",
	6: &"floor_wave",
	8: &"air_wave",
	10: &"heavy_ring",
}
const PHRASE_CHART_P2: Dictionary = {
	0: &"floor_wave",
	1: &"floor_wave",
	3: &"air_wave",
	5: &"gold_ring",
	6: &"heavy_ring",
	8: &"floor_wave",
	9: &"air_wave",
	10: &"heavy_ring",
}

const LAYER_NAMES: Array[String] = ["鼓", "风琴", "弦乐", "瓷铃"]

@onready var camera: Camera3D = $Camera3D
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var audio_chime: AudioChime = $AudioChime
@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossOrgan = $BossOrgan
@onready var decor_root: Node3D = $OrganDecor
@onready var escape_zone: Area3D = $EscapeZone
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var combo_label: Label = $HUD/TopLeft/Panel/VBox/ComboLabel
@onready var layer_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/LayerRow
@onready var gold_dust_label: Label = $HUD/TopLeft/Panel/VBox/GoldDustLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var phrase_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/PhraseLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton

# 公开状态与统计（供冒烟测试与 HUD 查询）
var chamber_gravity_g: float = 0.25
var vacuum_mode: bool = false
var opening_demo_timer: float = OPENING_DEMO_DURATION
var bpm: float = BPM_P1
var beat_duration: float = BEAT_DUR_P1
var beat_combo: int = 0
var max_combo: int = 0
var gold_dust: int = 0
var audio_layer: int = 1
var lit_pipe_count: int = 4
var all_pipes_flash_timer: float = 0.0
var phrase_active: bool = true
var phrase_beat_index: int = 0
var breathe_open_active: bool = false
var breathe_timer: float = 0.0
var silence_drop_active: bool = false
var silence_drop_timer: float = 0.0
var silence_drop_triggered: bool = false
var forte_burst_count: int = 0

var active_waves: Array[Dictionary] = []
var last_judgement: StringName = &""
var last_damage_dealt: int = 0
var air_braces: int = 0
var air_pushes: int = 0
var floor_dodges: int = 0
var gold_parries: int = 0
var heavy_parries: int = 0
var spike_wall_hits: int = 0
var waves_missed: int = 0

var _beat_elapsed: float = 0.0
var _beat_phase: float = 0.0
var _next_wave_id: int = 1
var _telegraph_kind: StringName = &""
var _telegraph_strength: float = 0.0
var _pending_chord_timer: float = 0.0
var _pending_chord_action: StringName = &""
var _prev_lb: bool = false
var _prev_rb: bool = false
var _prev_b: bool = false
var _prev_retry_down: bool = false
var _player_in_escape_zone: bool = false
var _escape_hold_timer: float = 0.0
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _anim_time: float = 0.0
var _forte_flash_timer: float = 0.0

# 空气波推力 / RB 原地稳身物理状态
var _wind_push_timer: float = 0.0
var _wind_push_vel_x: float = 0.0
var _wind_brace_timer: float = 0.0
var _wind_brace_anchor_x: float = 0.0
var _spike_cooldown: float = 0.0
var _spike_glow_level: float = 0.25
var _cam_fov_pulse: float = 0.0

# 16 根风琴管 / 教堂光束 / 两侧刺墙材质
var _pipe_mats: Array[StandardMaterial3D] = []
var _pipe_meshes: Array[MeshInstance3D] = []
var _pipe_glow_levels: Array[float] = []
var _beam_mats: Array[StandardMaterial3D] = []
var _spike_warn_mats: Array[StandardMaterial3D] = []
var _rose_wheel: Node3D
var _wave_fx_vfx: Array[Dictionary] = []
var _dust_vfx: Array[Dictionary] = []
var _hp_pips: Array[ColorRect] = []
var _layer_chips: Array[Label] = []
var _sys_font: SystemFont

# 程序化分层合成音频引擎
var _music_player: AudioStreamPlayer
var _music_playback: AudioStreamGeneratorPlayback
var _synth_time: float = 0.0
var _synth_beat_env: float = 0.0
var _synth_chime_env: float = 0.0
var _synth_chime_freq: float = 587.33
var _synth_kick_env: float = 0.0
var _synth_kick_phase: float = 0.0
var _synth_forte_env: float = 0.0
var _synth_chord_idx: int = 0
var _synth_step_timer: float = 0.0
var _synth_arp_idx: int = 0
var _synth_organ_phases: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _synth_string_phases: Array[float] = [0.0, 0.0, 0.0]
var _synth_chime_phase: float = 0.0
var _synth_forte_phases: Array[float] = [0.0, 0.0, 0.0, 0.0]
# 4 类声波发波专属提示音包络（盲听也能分辨 A / RB / LB / B+LB！）
var _cue_air_env: float = 0.0
var _cue_floor_env: float = 0.0
var _cue_floor_phase: float = 0.0
var _cue_gold_env: float = 0.0
var _cue_gold_phase: float = 0.0
var _cue_heavy_env: float = 0.0
var _cue_heavy_phase: float = 0.0
var _noise_seed: int = 1337

# D 小调 / 圣堂管风琴和弦进行（Dm -> Bb -> F -> C）
const CHORD_FREQS: Array = [
	[146.83, 220.00, 261.63, 349.23],
	[116.54, 174.61, 233.08, 293.66],
	[174.61, 220.00, 261.63, 349.23],
	[130.81, 196.00, 261.63, 329.63],
]
const CHIME_ARP: Array[float] = [587.33, 698.46, 880.00, 1046.50, 880.00, 698.46, 659.25, 523.25]


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_build_cosmic_organ_hall()
	_build_spike_hazard_walls()
	_build_hp_pips()
	_build_layer_chips()
	_apply_cjk_system_font()
	_setup_music_synth()

	if player != null:
		player.collision_mask = 1
		player.gravity_strength = LOW_GRAVITY_STRENGTH
		player.set_in_power_zone(true)
		player.audio_chime = audio_chime
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_show_toast)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if boss != null:
		boss.audio_chime = audio_chime
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.silence_drop_requested.connect(trigger_silence_drop)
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
		camera.position = Vector3(0.0, 8.8, 28.0)
		camera.rotation = Vector3.ZERO
		camera.fov = 42.0

	_update_combo_layers()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("看波听拍！A 跳低波 · RB 顶青白气浪原地稳 · LB 弹金环 · B+LB/LB+RB 破红环", Color(1.0, 0.88, 0.34))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_music_playback = null
	if _music_player != null:
		_music_player.stop()
		_music_player.stream = null


func _process(_delta: float) -> void:
	_fill_music_buffer()


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_toast_timer = maxf(0.0, _toast_timer - delta)
	_spike_cooldown = maxf(0.0, _spike_cooldown - delta)
	_cam_fov_pulse = maxf(0.0, _cam_fov_pulse - delta * 2.2)
	all_pipes_flash_timer = maxf(0.0, all_pipes_flash_timer - delta)
	_forte_flash_timer = maxf(0.0, _forte_flash_timer - delta)
	if _toast_timer <= 0.0 and toast_label != null and toast_label.text != "":
		toast_label.text = ""

	# R 秒重打
	var r_down: bool = Input.is_physical_key_pressed(KEY_R)
	if r_down and not _prev_retry_down:
		reset_fight()
		_prev_retry_down = r_down
		return
	_prev_retry_down = r_down

	# 高位撤离门（按住 RT 0.6s 返回枢纽）
	if _player_in_escape_zone and Input.is_action_pressed(&"tether_magnet"):
		_escape_hold_timer += delta
		if _escape_hold_timer >= ESCAPE_HOLD_DURATION:
			_escape_to_hub()
			return
	else:
		_escape_hold_timer = 0.0

	# 常驻通电 + 生态重力（D-85）
	if player != null:
		if not player.in_power_zone:
			player.set_in_power_zone(true)
		var target_grav: float = chamber_gravity_g * 34.0
		if absf(player.gravity_strength - target_grav) > 0.05:
			player.gravity_strength = target_grav

	_poll_action_input(delta)
	_apply_wind_physics(delta)
	advance_rhythm_clock(delta)
	_check_spike_walls()
	_tick_wave_fx_vfx(delta)
	_tick_dust_vfx(delta)
	_update_organ_visuals(delta)
	_update_camera_shake(delta)
	_refresh_boss_hud()


## ── 对外暴露的节拍与物理声波推进（真实帧与 headless 冒烟测试 100% 同路径）──
func advance_rhythm_clock(delta: float) -> void:
	if boss != null and boss.is_defeated:
		_beat_phase = fposmod(_beat_phase + delta / BEAT_DUR_P1, 1.0)
		boss.set_beat_pulse(_beat_phase, 4, beat_combo)
		return

	# P2 高潮：0.5s 突降静默 → 全管齐鸣金色强奏！
	if silence_drop_active:
		silence_drop_timer -= delta
		if silence_drop_timer <= 0.0:
			silence_drop_active = false
			forte_burst_count += 1
			_forte_flash_timer = 1.0
			_cam_fov_pulse = 1.0
			all_pipes_flash_timer = 1.15
			_synth_forte_env = 1.0
			if boss != null:
				boss.set_silence_drop_visual(false)
				boss.trigger_forte_burst()
			if audio_chime != null:
				audio_chime.play_jackpot_chime()
			_spawn_gold_dust_burst(20)
			spawn_physical_wave(&"heavy_ring")
			_show_toast("★ 全管齐鸣！金色强奏大波来袭 — B+LB / LB+RB 破之！", Color(1.0, 0.90, 0.36))
		return

	# 开场 1.2s 无害演示期（红线 #1：不锁操控，让玩家听见管风琴呼吸与第一声提示）
	if opening_demo_timer > 0.0:
		opening_demo_timer = maxf(0.0, opening_demo_timer - delta)
		_beat_phase = fposmod(_beat_phase + delta / beat_duration, 1.0)
		if boss != null:
			boss.set_beat_pulse(_beat_phase, 1, 0)
		return

	# 喘息降落期（零软锁保障：无声波、无刺墙威胁，X/J 挥鞭稳砍 3 HP！）
	if breathe_open_active:
		breathe_timer -= delta
		_beat_phase = fposmod(_beat_phase + delta / beat_duration, 1.0)
		if boss != null:
			boss.set_beat_pulse(_beat_phase, audio_layer, beat_combo)
		if breathe_timer <= 0.0:
			_exit_breathe_open()
		return

	# 推进节拍钟
	_beat_elapsed += delta
	while _beat_elapsed >= beat_duration:
		_beat_elapsed -= beat_duration
		_on_beat_tick()
	_beat_phase = clampf(_beat_elapsed / beat_duration, 0.0, 1.0)

	# 驱动 Boss 蓄力预告（提前 1 拍预警下一波的颜色/形态）
	var chart: Dictionary = PHRASE_CHART_P2 if (boss != null and boss.phase == 2) else PHRASE_CHART_P1
	if phrase_beat_index < PHRASE_BEATS and chart.has(phrase_beat_index):
		_telegraph_kind = StringName(chart[phrase_beat_index])
		_telegraph_strength = clampf(_beat_phase * 1.15, 0.0, 1.0)
	else:
		_telegraph_kind = &""
		_telegraph_strength = 0.0

	if boss != null:
		boss.set_beat_pulse(_beat_phase, audio_layer, beat_combo)
		boss.set_telegraph(_telegraph_kind, _telegraph_strength)

	# 推进全部真实 3D 物理声波
	_tick_physical_waves(delta)

	# 乐句 12 拍全部播完且场上声波清空 → 进入 2.8s BREATHE_OPEN！
	if phrase_beat_index >= PHRASE_BEATS and active_waves.is_empty():
		enter_breathe_open(BREATHE_DURATION)


func _on_beat_tick() -> void:
	_synth_beat_env = 1.0
	if phrase_beat_index % 2 == 0:
		_synth_kick_env = 1.0
	if phrase_beat_index % 4 == 0:
		_synth_chord_idx = (_synth_chord_idx + 1) % CHORD_FREQS.size()

	var chart: Dictionary = PHRASE_CHART_P2 if (boss != null and boss.phase == 2) else PHRASE_CHART_P1
	if phrase_beat_index < PHRASE_BEATS and chart.has(phrase_beat_index):
		var kind: StringName = StringName(chart[phrase_beat_index])
		spawn_physical_wave(kind)

	phrase_beat_index += 1


## 生成一道真实的 3D 全局扩散物理声波（颜色 × 形状 × 物理碰撞）
func spawn_physical_wave(kind: StringName, start_radius: float = -1.0) -> Dictionary:
	var is_p2: bool = boss != null and boss.phase == 2
	var origin_y: float = boss.bell_world_y - 0.8 if boss != null else 5.8
	var speed: float = SPEED_GOLD_P1
	var r0: float = 1.6 if start_radius < 0.0 else start_radius
	var nodes: Array[Node3D] = []
	var mats: Array[StandardMaterial3D] = []

	match kind:
		&"air_wave":
			speed = SPEED_AIR_P2 if is_p2 else SPEED_AIR_P1
			origin_y = 3.2
			# 左右对称高大青白弧形气墙（清晰传递“横向强风推人！”）
			for side in [-1.0, 1.0]:
				var wall := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.55, 6.6, 1.8)
				wall.mesh = bm
				var mat := StandardMaterial3D.new()
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.albedo_color = Color(0.58, 0.96, 1.0, 0.72)
				mat.emission_enabled = true
				mat.emission = Color(0.32, 0.90, 1.0)
				mat.emission_energy_multiplier = 2.8
				wall.material_override = mat
				wall.position = Vector3(side * r0, origin_y, 0.25)
				wall.rotation = Vector3(0.0, 0.0, side * -0.14)
				add_child(wall)
				nodes.append(wall)
				mats.append(mat)
				# 气浪前沿亮刃
				var crest := MeshInstance3D.new()
				var cm := BoxMesh.new()
				cm.size = Vector3(0.22, 7.2, 2.0)
				crest.mesh = cm
				var cmat := StandardMaterial3D.new()
				cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				cmat.albedo_color = Color(0.92, 1.0, 1.0, 0.90)
				cmat.emission_enabled = true
				cmat.emission = Color(0.76, 0.98, 1.0)
				cmat.emission_energy_multiplier = 3.6
				crest.material_override = cmat
				crest.position = Vector3(side * 0.28, 0.0, 0.0)
				wall.add_child(crest)
				mats.append(cmat)
				# 3 条横向飞掠风痕（强化高速气浪推力感）
				for si in range(3):
					var streak := MeshInstance3D.new()
					var st_m := BoxMesh.new()
					st_m.size = Vector3(1.85 + float(si) * 0.45, 0.14, 0.18)
					streak.mesh = st_m
					var st_mat := StandardMaterial3D.new()
					st_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					st_mat.albedo_color = Color(0.78, 0.98, 1.0, 0.68)
					st_mat.emission_enabled = true
					st_mat.emission = Color(0.55, 0.95, 1.0)
					st_mat.emission_energy_multiplier = 2.6
					streak.material_override = st_mat
					streak.position = Vector3(-side * 1.15, -2.1 + float(si) * 2.1, 0.32)
					wall.add_child(streak)
					mats.append(st_mat)

		&"floor_wave":
			speed = SPEED_FLOOR_P2 if is_p2 else SPEED_FLOOR_P1
			origin_y = 0.44
			# 贴地金白涟漪波（齐膝高，小骊龙跳泉味！）
			for side in [-1.0, 1.0]:
				var ripple := MeshInstance3D.new()
				var rm := BoxMesh.new()
				rm.size = Vector3(1.15, 0.88, 1.9)
				ripple.mesh = rm
				var mat := StandardMaterial3D.new()
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.albedo_color = Color(1.0, 0.96, 0.80, 0.90)
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.90, 0.52)
				mat.emission_energy_multiplier = 3.0
				ripple.material_override = mat
				ripple.position = Vector3(side * r0, origin_y, 0.35)
				add_child(ripple)
				nodes.append(ripple)
				mats.append(mat)

		&"gold_ring":
			speed = SPEED_GOLD_P2 if is_p2 else SPEED_GOLD_P1
			origin_y = boss.bell_world_y - 1.0 if boss != null else 5.2
			# 厚实暗金共鸣圆环
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.88
			tm.outer_radius = 1.04
			tm.rings = 48
			tm.ring_segments = 12
			ring.mesh = tm
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(1.0, 0.78, 0.24, 0.94)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.72, 0.18)
			mat.emission_energy_multiplier = 3.4
			ring.material_override = mat
			ring.position = Vector3(0.0, origin_y, 0.45)
			ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			ring.scale = Vector3(r0, r0, 1.0)
			add_child(ring)
			nodes.append(ring)
			mats.append(mat)

		&"heavy_ring":
			speed = SPEED_HEAVY_P2 if is_p2 else SPEED_HEAVY_P1
			origin_y = boss.bell_world_y - 1.0 if boss != null else 5.2
			# 金红双层重锤光圈（D-83 红激光蓄力大招！）
			for li in range(2):
				var ring := MeshInstance3D.new()
				var tm := TorusMesh.new()
				tm.inner_radius = 0.84 if li == 0 else 0.96
				tm.outer_radius = 1.02 if li == 0 else 1.08
				tm.rings = 48
				tm.ring_segments = 12
				ring.mesh = tm
				var mat := StandardMaterial3D.new()
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				var col: Color = Color(1.0, 0.24, 0.18, 0.96) if li == 0 else Color(1.0, 0.86, 0.26, 0.96)
				mat.albedo_color = col
				mat.emission_enabled = true
				mat.emission = Color(col.r, col.g, col.b)
				mat.emission_energy_multiplier = 4.0
				ring.material_override = mat
				ring.position = Vector3(0.0, origin_y, 0.50 + float(li) * 0.08)
				ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
				ring.scale = Vector3(r0, r0, 1.0)
				add_child(ring)
				nodes.append(ring)
				mats.append(mat)
				if li == 0:
					# 外环 8 颗菱形警报齿（色盲也能一眼区别于柔和的暗金圆环！）
					for ti in range(8):
						var tooth := MeshInstance3D.new()
						var tm_box := BoxMesh.new()
						tm_box.size = Vector3(0.22, 0.22, 0.14)
						tooth.mesh = tm_box
						var ang: float = float(ti) * TAU / 8.0
						tooth.position = Vector3(cos(ang) * 1.08, 0.0, sin(ang) * 1.08)
						tooth.rotation = Vector3(0.0, ang + PI * 0.25, 0.0)
						tooth.material_override = mat
						ring.add_child(tooth)

	if boss != null:
		boss.trigger_clapper_strike(kind)
	_trigger_wave_cue_synth(kind)

	var wave := {
		"id": _next_wave_id,
		"kind": kind,
		"radius": r0,
		"speed": speed,
		"origin_y": origin_y,
		"resolved": false,
		"passed_player": false,
		"nodes": nodes,
		"mats": mats,
	}
	_next_wave_id += 1
	active_waves.append(wave)
	return wave


func _tick_physical_waves(delta: float) -> void:
	var has_air_wave: bool = false
	var idx: int = active_waves.size() - 1
	while idx >= 0:
		var w: Dictionary = active_waves[idx]
		var kind: StringName = StringName(w["kind"])
		var r: float = float(w["radius"]) + float(w["speed"]) * delta
		w["radius"] = r

		if kind == &"air_wave":
			has_air_wave = true

		# 同步 3D 网格位置/缩放
		_sync_wave_visuals(w)

		# 实时碰撞/躲避检测
		if not bool(w["resolved"]) and player != null and boss != null and not boss.is_defeated:
			_check_passive_wave_collision(w)

		if r >= WAVE_MAX_RADIUS:
			_free_wave_nodes(w)
			active_waves.remove_at(idx)
		else:
			active_waves[idx] = w
		idx -= 1

	var target_spike_glow: float = 0.95 if (has_air_wave or _telegraph_kind == &"air_wave") else 0.25
	_spike_glow_level = lerpf(_spike_glow_level, target_spike_glow, minf(1.0, delta * 7.0))


func _sync_wave_visuals(w: Dictionary) -> void:
	var kind: StringName = StringName(w["kind"])
	var r: float = float(w["radius"])
	var origin_y: float = float(w["origin_y"])
	var alpha: float = clampf(1.0 - maxf(0.0, r - 11.5) / 6.0, 0.0, 1.0)
	var nodes: Array = w["nodes"]
	var mats: Array = w["mats"]

	if kind == &"air_wave" or kind == &"floor_wave":
		for i in range(nodes.size()):
			var side: float = -1.0 if i == 0 else 1.0
			var n := nodes[i] as Node3D
			if is_instance_valid(n):
				n.position = Vector3(side * r, origin_y, n.position.z)
	else:
		for n_raw in nodes:
			var n := n_raw as Node3D
			if is_instance_valid(n):
				n.scale = Vector3(r, r, 1.0)

	for m_raw in mats:
		var m := m_raw as StandardMaterial3D
		if m != null:
			m.albedo_color.a = alpha * (0.76 if kind == &"air_wave" else 0.94)


func _check_passive_wave_collision(w: Dictionary) -> void:
	var kind: StringName = StringName(w["kind"])
	var r: float = float(w["radius"])
	var px: float = player.global_position.x
	var py: float = player.global_position.y
	var abs_x: float = absf(px)

	match kind:
		&"floor_wave":
			# 贴地金白涟漪波：扫到玩家脚下（或玩家蹲正中）时若在空中则成功跃过！
			var floor_hit_band: bool = absf(r - abs_x) <= FLOOR_HIT_HALF_WIDTH or (abs_x < 1.65 and r <= 2.15)
			if floor_hit_band:
				w["passed_player"] = true
				if py >= FLOOR_CLEAR_HEIGHT:
					w["resolved"] = true
					_reward_floor_dodge()
				else:
					w["resolved"] = true
					_punish_floor_hit()
			elif bool(w["passed_player"]) and r > abs_x + FLOOR_HIT_HALF_WIDTH:
				w["resolved"] = true

		&"air_wave":
			# 青白空气波：扫过身体（含正中逃课区）时没处于 RB 顶风稳身状态 → 猛推向绯红刺墙！
			var air_hit_band: bool = absf(r - abs_x) <= AIR_HIT_HALF_WIDTH or (abs_x < 1.65 and r <= 2.15)
			if air_hit_band:
				if _wind_brace_timer > 0.0:
					w["resolved"] = true
					_reward_air_brace()
				else:
					w["resolved"] = true
					_punish_air_push(1.0 if px >= 0.0 else -1.0)

		&"gold_ring":
			var dist: float = _player_distance_to_wave_center(w)
			if r >= dist + RING_HIT_HALF_WIDTH * 0.55:
				w["resolved"] = true
				_punish_ring_hit(&"gold_ring")

		&"heavy_ring":
			var dist_h: float = _player_distance_to_wave_center(w)
			if r >= dist_h + RING_HIT_HALF_WIDTH * 0.55:
				w["resolved"] = true
				_punish_ring_hit(&"heavy_ring")


func _player_distance_to_wave_center(w: Dictionary) -> float:
	if player == null:
		return 99.0
	var p := Vector2(player.global_position.x, player.global_position.y)
	var c := Vector2(0.0, float(w["origin_y"]))
	return p.distance_to(c)


## ── 实时输入监听（RB 顶风 / LB 弹金环 / B+LB 或 LB+RB 破红环）──
func _poll_action_input(delta: float) -> void:
	var hold_lb: bool = Input.is_action_pressed(&"bell_tuck")
	var hold_rb: bool = Input.is_action_pressed(&"dash_jet")
	var hold_b: bool = Input.is_action_pressed(&"iron_ball")

	var just_lb: bool = Input.is_action_just_pressed(&"bell_tuck") or (hold_lb and not _prev_lb)
	var just_rb: bool = Input.is_action_just_pressed(&"dash_jet") or (hold_rb and not _prev_rb)
	var just_b: bool = Input.is_action_just_pressed(&"iron_ball") or (hold_b and not _prev_b)

	_prev_lb = hold_lb
	_prev_rb = hold_rb
	_prev_b = hold_b

	if breathe_open_active or silence_drop_active or (boss != null and boss.is_defeated):
		_pending_chord_action = &""
		_pending_chord_timer = 0.0
		return

	# 处理 85ms 合按容错窗（B+LB 或 LB+RB）
	if _pending_chord_timer > 0.0:
		_pending_chord_timer -= delta
		if (hold_lb and hold_rb) or (hold_b and hold_lb):
			_pending_chord_action = &""
			_pending_chord_timer = 0.0
			attempt_wave_counter(&"heavy_ring")
			return
		elif _pending_chord_timer <= 0.0:
			var fallback: StringName = _pending_chord_action
			_pending_chord_action = &""
			attempt_wave_counter(fallback)
			return

	# 同帧双按：立即触发绯红重锤大圈反击！
	if (just_lb and (hold_rb or hold_b)) or (just_rb and hold_lb) or (just_b and hold_lb):
		_pending_chord_action = &""
		_pending_chord_timer = 0.0
		attempt_wave_counter(&"heavy_ring")
		return

	if just_rb:
		# 正在被吹飞时按 RB 也能瞬间刹车挣脱！
		if _wind_push_timer > 0.0:
			_start_wind_brace()
		if _is_wave_in_window(&"heavy_ring"):
			_pending_chord_action = &"air_wave"
			_pending_chord_timer = CHORD_UPGRADE_GRACE
		else:
			attempt_wave_counter(&"air_wave")
	elif just_lb:
		if _is_wave_in_window(&"heavy_ring"):
			_pending_chord_action = &"gold_ring"
			_pending_chord_timer = CHORD_UPGRADE_GRACE
		else:
			attempt_wave_counter(&"gold_ring")


func _is_wave_in_window(kind: StringName) -> bool:
	if player == null:
		return false
	for w in active_waves:
		if bool(w["resolved"]) or StringName(w["kind"]) != kind:
			continue
		var r: float = float(w["radius"])
		var target_r: float = absf(player.global_position.x) if (kind == &"air_wave" or kind == &"floor_wave") else _player_distance_to_wave_center(w)
		var half_w: float = AIR_HIT_HALF_WIDTH + 0.65 if kind == &"air_wave" else RING_HIT_HALF_WIDTH + 0.65
		if absf(r - target_r) <= half_w:
			return true
	return false


## 统一声波反制接口（真实操作 & headless 冒烟测试 100% 同路径）
func attempt_wave_counter(action_kind: StringName) -> Dictionary:
	if boss == null or player == null or boss.is_defeated or breathe_open_active or silence_drop_active:
		return {"hit": false, "reason": &"inactive", "damage": 0}

	var best_idx: int = -1
	var best_dist: float = INF
	for i in range(active_waves.size()):
		var w: Dictionary = active_waves[i]
		if bool(w["resolved"]) or StringName(w["kind"]) != action_kind:
			continue
		var r: float = float(w["radius"])
		var target_r: float = absf(player.global_position.x) if action_kind == &"air_wave" else _player_distance_to_wave_center(w)
		var half_w: float = (AIR_HIT_HALF_WIDTH + 0.85) if action_kind == &"air_wave" else (RING_HIT_HALF_WIDTH + 0.85)
		var diff: float = absf(r - target_r)
		if diff <= half_w and diff < best_dist:
			best_dist = diff
			best_idx = i

	if best_idx < 0:
		return {"hit": false, "reason": &"out_of_range", "damage": 0}

	var hit_wave: Dictionary = active_waves[best_idx]
	hit_wave["resolved"] = true
	active_waves[best_idx] = hit_wave

	var dmg: int = 0
	var applied: int = 0
	match action_kind:
		&"air_wave":
			_start_wind_brace()
			dmg = BossOrgan.AIR_COUNTER_DAMAGE
			applied = _reward_air_brace()

		&"gold_ring":
			gold_parries += 1
			beat_combo += 1
			max_combo = maxi(max_combo, beat_combo)
			_update_combo_layers()
			var dust_g: int = 5 + audio_layer * 2
			gold_dust += dust_g
			dmg = BossOrgan.AMBER_COUNTER_DAMAGE
			applied = boss.apply_rhythm_damage(dmg, &"gold_ring", "-%d 弹环反震!" % dmg, Color(1.0, 0.78, 0.24))
			_spawn_wave_fx(Color(1.0, 0.74, 0.18), 1.4, 8.8, 0.36, boss.bell_world_y - 1.0)
			_spawn_gold_dust_burst(8)
			if audio_chime != null:
				audio_chime.play_parry_ding()
			_show_toast("弹反成功! LB -%d · +%d金屑" % [dmg, dust_g], Color(1.0, 0.84, 0.28))
			last_judgement = &"gold_parry"

		&"heavy_ring":
			heavy_parries += 1
			var mult: float = get_combo_multiplier(beat_combo)
			dmg = int(roundf(float(BossOrgan.DOUBLE_BASE_DAMAGE) * mult))
			beat_combo += 2
			max_combo = maxi(max_combo, beat_combo)
			_update_combo_layers()
			all_pipes_flash_timer = 0.78
			var dust_h: int = 12 + audio_layer * 3
			gold_dust += dust_h
			applied = boss.apply_rhythm_damage(dmg, &"heavy_ring", "-%d 破重锤! (×%.1f)" % [dmg, mult], Color(1.0, 0.90, 0.28))
			_spawn_wave_fx(Color(1.0, 0.86, 0.26), 1.6, 15.0, 0.52, boss.bell_world_y - 1.0)
			_spawn_gold_dust_burst(18)
			if audio_chime != null:
				audio_chime.play_heavy_clash_boom()
			_show_toast("★ 红光重圈破击! -%d (×%.1f) 全16管齐亮!" % [dmg, mult], Color(1.0, 0.92, 0.34))
			last_judgement = &"heavy_parry"

	last_damage_dealt = applied
	_refresh_player_hud()
	return {
		"hit": true,
		"kind": action_kind,
		"damage": dmg,
		"applied_damage": applied,
		"combo": beat_combo,
		"layer": audio_layer,
		"gold_dust": gold_dust,
	}


func _start_wind_brace() -> void:
	if player == null:
		return
	# 核心爽点：RB 冲量正好抵消空气波推力 → 原地锚定稳身！
	_wind_push_timer = 0.0
	_wind_push_vel_x = 0.0
	_wind_brace_timer = WIND_BRACE_DURATION
	_wind_brace_anchor_x = player.global_position.x
	player.velocity.x = 0.0
	# 面朝大钟迎风而立
	player.facing = -1.0 if player.global_position.x >= 0.0 else 1.0
	var cur_inv: float = float(player.get("_invuln_timer"))
	player.set("_invuln_timer", maxf(cur_inv, 0.52))


func _reward_air_brace() -> int:
	air_braces += 1
	beat_combo += 1
	max_combo = maxi(max_combo, beat_combo)
	_update_combo_layers()
	var dust_a: int = 5 + audio_layer * 2
	gold_dust += dust_a
	var dmg: int = BossOrgan.AIR_COUNTER_DAMAGE
	var applied: int = 0
	if boss != null:
		applied = boss.apply_rhythm_damage(dmg, &"air_wave", "-%d 顶风破浪!" % dmg, Color(0.38, 0.96, 1.0))
	_spawn_wave_fx(Color(0.34, 0.94, 1.0), 0.9, 9.2, 0.32, player.global_position.y if player != null else 2.0)
	_spawn_wind_shear_vfx()
	if audio_chime != null:
		audio_chime.play_jelly_pulse(true)
	_show_toast("顶风稳住原地! RB -%d · +%d金屑" % [dmg, dust_a], Color(0.42, 0.96, 1.0))
	last_judgement = &"air_brace"
	last_damage_dealt = applied
	_refresh_player_hud()
	return applied


func _reward_floor_dodge() -> void:
	floor_dodges += 1
	beat_combo += 1
	max_combo = maxi(max_combo, beat_combo)
	_update_combo_layers()
	var dust_f: int = 3 + audio_layer
	gold_dust += dust_f
	var dmg: int = BossOrgan.FLOOR_DODGE_DAMAGE
	if boss != null:
		boss.apply_rhythm_damage(dmg, &"floor_wave", "-%d 跳波共鸣!" % dmg, Color(0.98, 0.96, 0.72))
	if audio_chime != null:
		audio_chime.play_jelly_pulse(false)
	_show_toast("踩拍跃过低波! -%d" % dmg, Color(0.98, 0.96, 0.74))
	last_judgement = &"floor_dodge"
	_refresh_player_hud()


func _punish_air_push(push_dir: float) -> void:
	if vacuum_mode:
		# D-85/D-13 真空模式无空气传风推力，仅清连击并提示真空弱化
		waves_missed += 1
		beat_combo = 0
		_update_combo_layers()
		_show_toast("真空区无气流推力！仍可 RB 迎波反震", Color(0.72, 0.88, 1.0))
		last_judgement = &"air_vacuum_null"
		_refresh_player_hud()
		return
	waves_missed += 1
	air_pushes += 1
	beat_combo = 0
	_update_combo_layers()
	_wind_push_vel_x = push_dir * WIND_PUSH_SPEED
	_wind_push_timer = WIND_PUSH_DURATION
	if player != null:
		player.velocity.x = _wind_push_vel_x
		player.velocity.y = maxf(player.velocity.y, 2.8)
	_on_camera_shake(0.18, 0.14)
	_show_toast("被空气波吹飞! 快按 RB 稳住，别撞刺墙!", Color(1.0, 0.56, 0.40))
	last_judgement = &"air_pushed"
	_refresh_player_hud()


func _punish_floor_hit() -> void:
	waves_missed += 1
	beat_combo = 0
	_update_combo_layers()
	if player != null:
		var push_dir: float = 1.0 if player.global_position.x >= 0.0 else -1.0
		player.take_damage(1, Vector3(push_dir, 0.55, 0.0), &"floor_wave")
	_show_toast("绊到贴地波! 连击归零（按 A 跳过去）", Color(1.0, 0.58, 0.42))
	last_judgement = &"floor_hit"
	_refresh_player_hud()


func _punish_ring_hit(kind: StringName) -> void:
	waves_missed += 1
	beat_combo = 0
	_update_combo_layers()
	if player != null:
		var push_dir: float = 1.0 if player.global_position.x >= 0.0 else -1.0
		player.take_damage(1, Vector3(push_dir, 0.45, 0.0), kind)
		if kind == &"heavy_ring":
			_wind_push_vel_x = push_dir * 16.0
			_wind_push_timer = 0.42
	if kind == &"heavy_ring":
		_show_toast("红光重圈命中!（B+LB 或 LB+RB 反破）", Color(1.0, 0.40, 0.34))
	else:
		_show_toast("漏弹暗金光圈!（光圈碰到瞬间按 LB）", Color(1.0, 0.62, 0.34))
	last_judgement = &"ring_hit"
	_refresh_player_hud()


func _apply_wind_physics(delta: float) -> void:
	if player == null:
		return
	if _wind_brace_timer > 0.0:
		_wind_brace_timer = maxf(0.0, _wind_brace_timer - delta)
		# 原地钉死（完全抵消 RB 冲量与气浪推力！）
		player.global_position.x = lerpf(player.global_position.x, _wind_brace_anchor_x, minf(1.0, delta * 24.0))
		player.velocity.x = 0.0
	elif _wind_push_timer > 0.0:
		_wind_push_timer = maxf(0.0, _wind_push_timer - delta)
		var decay: float = clampf(_wind_push_timer / WIND_PUSH_DURATION, 0.15, 1.0)
		player.velocity.x = _wind_push_vel_x * decay


func _check_spike_walls() -> void:
	if player == null or boss == null or boss.is_defeated or breathe_open_active:
		return
	# 高位撤离门龛上方安全不刺人
	if player.global_position.y >= 9.6:
		return
	if _spike_cooldown > 0.0:
		return
	if absf(player.global_position.x) >= SPIKE_WALL_X:
		var side: float = 1.0 if player.global_position.x >= 0.0 else -1.0
		var rebound_dir: float = -side
		spike_wall_hits += 1
		_spike_cooldown = SPIKE_COOLDOWN_DURATION
		_wind_push_timer = 0.0
		_wind_push_vel_x = 0.0
		player.global_position.x = side * (SPIKE_WALL_X - 0.65)
		player.velocity.x = rebound_dir * 10.5
		player.velocity.y = maxf(player.velocity.y, 4.5)
		player.take_damage(1, Vector3(rebound_dir, 0.5, 0.0), &"spike_wall")
		_on_camera_shake(0.24, 0.16)
		_show_toast("撞上绯红刺墙!（空气波来时按 RB 原地稳住！）", Color(1.0, 0.34, 0.28))
		_refresh_player_hud()


## D-85 生态兼容接口：动态切换重力倍率与真空状态
func set_chamber_gravity(gravity_g: float) -> void:
	chamber_gravity_g = clampf(gravity_g, 0.0, 2.0)
	if player != null:
		player.gravity_strength = chamber_gravity_g * 34.0


func set_vacuum_mode(in_vacuum: bool) -> void:
	vacuum_mode = in_vacuum
	if _music_player != null:
		_music_player.volume_db = -17.5 if vacuum_mode else -8.5


func enter_breathe_open(duration: float = BREATHE_DURATION) -> void:
	if boss != null and boss.is_defeated:
		return
	phrase_active = false
	breathe_open_active = true
	breathe_timer = duration
	_clear_all_waves()
	_wind_push_timer = 0.0
	_wind_brace_timer = 0.0
	_pending_chord_action = &""
	_pending_chord_timer = 0.0
	if boss != null:
		boss.set_breathe_open(true, duration)
	_show_toast("喘息降落! 靠近按 X/J 挥鞭稳砍 (3 HP/刀)", Color(0.54, 0.98, 0.86))


func _exit_breathe_open() -> void:
	breathe_open_active = false
	breathe_timer = 0.0
	phrase_active = true
	phrase_beat_index = 0
	_beat_elapsed = 0.0
	if boss != null:
		boss.set_breathe_open(false)


func trigger_silence_drop() -> void:
	if silence_drop_active or (boss != null and boss.is_defeated):
		return
	silence_drop_triggered = true
	silence_drop_active = true
	silence_drop_timer = SILENCE_DROP_DURATION
	breathe_open_active = false
	_clear_all_waves()
	_wind_push_timer = 0.0
	_wind_brace_timer = 0.0
	_pending_chord_action = &""
	_synth_kick_env = 0.0
	_synth_beat_env = 0.0
	_synth_chime_env = 0.0
	if boss != null:
		boss.set_silence_drop_visual(true)
	_show_toast("... 突降静默 0.5s ...", Color(0.88, 0.94, 1.0))


func _clear_all_waves() -> void:
	for w in active_waves:
		_free_wave_nodes(w)
	active_waves.clear()


func _free_wave_nodes(w: Dictionary) -> void:
	var nodes: Array = w.get("nodes", [])
	for n_raw in nodes:
		var n := n_raw as Node
		if is_instance_valid(n):
			n.queue_free()


func get_combo_multiplier(combo_val: int = -1) -> float:
	var c: int = beat_combo if combo_val < 0 else combo_val
	if c >= 8:
		return 1.6
	if c >= 4:
		return 1.3
	return 1.0


func get_audio_layer_for_combo(combo_val: int = -1) -> int:
	var c: int = beat_combo if combo_val < 0 else combo_val
	if c >= 12:
		return 4
	if c >= 8:
		return 3
	if c >= 4:
		return 2
	return 1


func get_lit_pipe_count_for_layer(layer: int) -> int:
	return clampi(layer, 1, 4) * 4


func _update_combo_layers() -> void:
	audio_layer = get_audio_layer_for_combo(beat_combo)
	lit_pipe_count = get_lit_pipe_count_for_layer(audio_layer)
	for i in range(_layer_chips.size()):
		var lit: bool = i < audio_layer
		_layer_chips[i].add_theme_color_override(
			"font_color",
			Color(1.0, 0.90, 0.34) if lit else Color(0.42, 0.48, 0.56, 0.72)
		)


func reset_fight() -> void:
	Engine.time_scale = 1.0
	bpm = BPM_P1
	beat_duration = BEAT_DUR_P1
	beat_combo = 0
	max_combo = 0
	gold_dust = 0
	audio_layer = 1
	lit_pipe_count = 4
	all_pipes_flash_timer = 0.0
	phrase_active = true
	phrase_beat_index = 0
	breathe_open_active = false
	breathe_timer = 0.0
	silence_drop_active = false
	silence_drop_timer = 0.0
	silence_drop_triggered = false
	forte_burst_count = 0
	_clear_all_waves()
	last_judgement = &""
	last_damage_dealt = 0
	air_braces = 0
	air_pushes = 0
	floor_dodges = 0
	gold_parries = 0
	heavy_parries = 0
	spike_wall_hits = 0
	waves_missed = 0
	_beat_elapsed = 0.0
	_beat_phase = 0.0
	_telegraph_kind = &""
	_telegraph_strength = 0.0
	_pending_chord_action = &""
	_pending_chord_timer = 0.0
	_wind_push_timer = 0.0
	_wind_push_vel_x = 0.0
	_wind_brace_timer = 0.0
	_spike_cooldown = 0.0
	_cam_fov_pulse = 0.0
	opening_demo_timer = 0.0
	_forte_flash_timer = 0.0
	_cue_air_env = 0.0
	_cue_floor_env = 0.0
	_cue_gold_env = 0.0
	_cue_heavy_env = 0.0
	_synth_kick_env = 0.0
	_synth_beat_env = 0.0
	_synth_chime_env = 0.0
	_synth_forte_env = 0.0
	_synth_chord_idx = 0
	for item in _wave_fx_vfx:
		var m := item["node"] as Node
		if is_instance_valid(m):
			m.queue_free()
	_wave_fx_vfx.clear()
	for d in _dust_vfx:
		var dn := d["node"] as Node
		if is_instance_valid(dn):
			dn.queue_free()
	_dust_vfx.clear()

	if player != null:
		player.reset_for_playground(PLAYER_START_POS)
		player.gravity_strength = LOW_GRAVITY_STRENGTH
		player.set_in_power_zone(true)
	if boss != null:
		boss.reset_boss()
	_update_combo_layers()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重置：120 HP · P1 100 BPM · 无 UI 动作踩拍！", Color(1.0, 0.88, 0.34))


## ── 场景建筑：32×18m 星空管风琴大厅 + 16 根瓷白/黄铜巨管 + 玫瑰花窗光轮 ──
func _build_cosmic_organ_hall() -> void:
	if decor_root == null:
		return

	var star_mat := StandardMaterial3D.new()
	star_mat.albedo_color = Color(0.95, 0.90, 0.72)
	star_mat.emission_enabled = true
	star_mat.emission = Color(0.88, 0.92, 1.0)
	star_mat.emission_energy_multiplier = 1.6
	for i in range(44):
		var star := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r: float = 0.06 + float(i % 4) * 0.03
		sm.radius = r
		sm.height = r * 2.0
		star.mesh = sm
		var sx: float = sin(float(i) * 19.7) * 19.5
		var sy: float = 2.0 + absf(cos(float(i) * 11.3)) * 16.5
		star.position = Vector3(sx, sy, -5.6)
		star.material_override = star_mat
		decor_root.add_child(star)

	_rose_wheel = Node3D.new()
	_rose_wheel.position = Vector3(0.0, 9.6, -4.4)
	decor_root.add_child(_rose_wheel)
	var rose_mat := StandardMaterial3D.new()
	rose_mat.albedo_color = Color(0.92, 0.74, 0.32)
	rose_mat.metallic = 0.78
	rose_mat.roughness = 0.30
	rose_mat.emission_enabled = true
	rose_mat.emission = Color(0.96, 0.78, 0.32)
	rose_mat.emission_energy_multiplier = 0.55

	var outer_rose := MeshInstance3D.new()
	var or_mesh := TorusMesh.new()
	or_mesh.inner_radius = 6.2
	or_mesh.outer_radius = 6.55
	or_mesh.rings = 48
	or_mesh.ring_segments = 10
	outer_rose.mesh = or_mesh
	outer_rose.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	outer_rose.material_override = rose_mat
	_rose_wheel.add_child(outer_rose)

	for i in range(12):
		var spoke := MeshInstance3D.new()
		var sp_mesh := BoxMesh.new()
		sp_mesh.size = Vector3(0.14, 12.4, 0.14)
		spoke.mesh = sp_mesh
		spoke.rotation = Vector3(0.0, 0.0, float(i) * PI / 6.0)
		spoke.material_override = rose_mat
		_rose_wheel.add_child(spoke)

	_pipe_mats.clear()
	_pipe_meshes.clear()
	_pipe_glow_levels.clear()
	_beam_mats.clear()

	var pipe_offsets: Array[float] = [
		-3.2, 3.2, -4.6, 4.6,
		-6.0, 6.0, -7.4, 7.4,
		-8.9, 8.9, -10.3, 10.3,
		-11.8, 11.8, -13.3, 13.3,
	]
	var pipe_heights: Array[float] = [
		11.0, 11.0, 12.8, 12.8,
		14.2, 14.2, 15.0, 15.0,
		13.6, 13.6, 12.0, 12.0,
		10.8, 10.8, 14.6, 14.6,
	]

	for i in range(PIPE_COUNT):
		var is_brass: bool = i % 2 == 0
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.84, 0.65, 0.28) if is_brass else Color(0.92, 0.90, 0.85)
		mat.metallic = 0.78 if is_brass else 0.14
		mat.roughness = 0.28 if is_brass else 0.36
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.80, 0.30) if is_brass else Color(0.76, 0.92, 1.0)
		mat.emission_energy_multiplier = 0.12
		_pipe_mats.append(mat)
		_pipe_glow_levels.append(0.12)

		var pipe := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.42 if is_brass else 0.36
		pm.bottom_radius = 0.42 if is_brass else 0.36
		pm.height = pipe_heights[i]
		pm.radial_segments = 16
		pipe.mesh = pm
		pipe.position = Vector3(pipe_offsets[i], pipe_heights[i] * 0.5, -3.5)
		pipe.material_override = mat
		pipe.add_to_group(&"organ_pipes")
		decor_root.add_child(pipe)
		_pipe_meshes.append(pipe)

		var cap := MeshInstance3D.new()
		var cap_mesh := TorusMesh.new()
		cap_mesh.inner_radius = 0.34
		cap_mesh.outer_radius = 0.48
		cap_mesh.rings = 16
		cap_mesh.ring_segments = 8
		cap.mesh = cap_mesh
		cap.position = Vector3(0.0, pipe_heights[i] * 0.5 - 0.1, 0.0)
		cap.material_override = rose_mat
		pipe.add_child(cap)

		if i % 4 == 0:
			var beam_mat := StandardMaterial3D.new()
			beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			beam_mat.albedo_color = Color(1.0, 0.86, 0.48, 0.05)
			beam_mat.emission_enabled = true
			beam_mat.emission = Color(1.0, 0.84, 0.42)
			beam_mat.emission_energy_multiplier = 1.4
			beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			var beam := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(2.8, 18.0, 0.15)
			beam.mesh = bm
			var layer_idx: int = int(i / 4)
			beam.position = Vector3(pipe_offsets[i] * 0.92, 9.0, -4.0)
			beam.rotation = Vector3(0.0, 0.0, (0.14 if layer_idx % 2 == 0 else -0.14))
			beam.material_override = beam_mat
			decor_root.add_child(beam)
			_beam_mats.append(beam_mat)


## ── 两侧绯红带刺谐振墙（不 RB 顶风就会被空气波推撞上去！）──
func _build_spike_hazard_walls() -> void:
	if decor_root == null:
		return
	_spike_warn_mats.clear()
	var spike_metal := StandardMaterial3D.new()
	spike_metal.albedo_color = Color(0.26, 0.18, 0.16)
	spike_metal.metallic = 0.85
	spike_metal.roughness = 0.36

	for side in [-1.0, 1.0]:
		var warn_mat := StandardMaterial3D.new()
		warn_mat.albedo_color = Color(0.96, 0.24, 0.18)
		warn_mat.emission_enabled = true
		warn_mat.emission = Color(1.0, 0.22, 0.16)
		warn_mat.emission_energy_multiplier = 0.8
		_spike_warn_mats.append(warn_mat)

		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.18, 9.2, 2.2)
		strip.mesh = sm
		strip.position = Vector3(side * 15.85, 4.6, 0.0)
		strip.material_override = warn_mat
		decor_root.add_child(strip)

		for si in range(9):
			var sy: float = 0.8 + float(si) * 0.98
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.26
			cm.height = 0.92
			cm.radial_segments = 8
			cone.mesh = cm
			cone.position = Vector3(side * 15.42, sy, 0.0)
			# 尖刺朝向大厅中央
			cone.rotation = Vector3(0.0, 0.0, PI * 0.5 * side)
			cone.material_override = spike_metal
			cone.add_to_group(&"spike_wall_cones")
			decor_root.add_child(cone)

			var tip_glow := MeshInstance3D.new()
			var gm := SphereMesh.new()
			gm.radius = 0.08
			gm.height = 0.16
			tip_glow.mesh = gm
			tip_glow.position = Vector3(0.0, 0.40, 0.0)
			tip_glow.material_override = warn_mat
			cone.add_child(tip_glow)


func _update_organ_visuals(delta: float) -> void:
	var beat_bump: float = maxf(0.0, 1.0 - _beat_phase * 2.5)
	if _rose_wheel != null:
		var rot_spd: float = 0.06 + float(audio_layer) * 0.045
		if silence_drop_active:
			rot_spd = 0.0
		_rose_wheel.rotation.z += delta * rot_spd

	var flash_all: bool = all_pipes_flash_timer > 0.0 or (boss != null and boss.is_defeated)
	for i in range(_pipe_mats.size()):
		var is_lit: bool = flash_all or i < lit_pipe_count
		var target_glow: float = 0.08
		if silence_drop_active:
			target_glow = 0.03
		elif flash_all:
			target_glow = 3.2 if all_pipes_flash_timer > 0.0 else 1.85
		elif is_lit:
			target_glow = 0.65 + float(audio_layer) * 0.34 + beat_bump * 0.95
		_pipe_glow_levels[i] = lerpf(_pipe_glow_levels[i], target_glow, minf(1.0, delta * 12.0))
		_pipe_mats[i].emission_energy_multiplier = _pipe_glow_levels[i]
		if i < _pipe_meshes.size():
			var s_y: float = 1.0 + (beat_bump * 0.045 if is_lit and not silence_drop_active else 0.0)
			if all_pipes_flash_timer > 0.0:
				s_y = 1.08
			_pipe_meshes[i].scale = Vector3(1.0, s_y, 1.0)

	for li in range(_beam_mats.size()):
		var active: bool = flash_all or li < audio_layer
		var ta: float = 0.02
		if silence_drop_active:
			ta = 0.005
		elif flash_all:
			ta = 0.24 if all_pipes_flash_timer > 0.0 else 0.16
		elif active:
			ta = 0.06 + float(audio_layer) * 0.032 + beat_bump * 0.04
		_beam_mats[li].albedo_color.a = lerpf(_beam_mats[li].albedo_color.a, ta, minf(1.0, delta * 8.0))

	for wm in _spike_warn_mats:
		wm.emission_energy_multiplier = lerpf(0.35, 3.2, _spike_glow_level) + beat_bump * 0.45

	if hall_light != null:
		var base_e: float = 0.95 + float(audio_layer) * 0.16
		if silence_drop_active:
			base_e = 0.42
		elif _forte_flash_timer > 0.0:
			base_e = 2.05
		elif boss != null and boss.is_defeated:
			base_e = 1.65
		hall_light.light_energy = lerpf(hall_light.light_energy, base_e, minf(1.0, delta * 8.0))

	if flash_overlay != null:
		if silence_drop_active:
			flash_overlay.color = Color(0.03, 0.06, 0.14, 0.42)
		elif _forte_flash_timer > 0.0:
			flash_overlay.color = Color(1.0, 0.92, 0.56, clampf(_forte_flash_timer * 0.38, 0.0, 0.38))
		else:
			flash_overlay.color.a = lerpf(flash_overlay.color.a, 0.0, minf(1.0, delta * 10.0))


## ── 程序化 4 层叠加管风琴音乐合成器（零外部音频！）──
func _setup_music_synth() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "OrganMusicSynth"
	_music_player.volume_db = -8.5
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = MIX_RATE
	stream.buffer_length = MUSIC_BUFFER_LEN
	_music_player.stream = stream
	add_child(_music_player)
	_music_player.play()
	var pb := _music_player.get_stream_playback()
	if pb is AudioStreamGeneratorPlayback:
		_music_playback = pb as AudioStreamGeneratorPlayback


func _trigger_wave_cue_synth(kind: StringName) -> void:
	match kind:
		&"air_wave":
			_cue_air_env = 1.0
		&"floor_wave":
			_cue_floor_env = 1.0
		&"gold_ring":
			_cue_gold_env = 1.0
		&"heavy_ring":
			_cue_heavy_env = 1.0


func _fill_music_buffer() -> void:
	if _music_playback == null:
		return
	var avail: int = _music_playback.get_frames_available()
	if avail <= 0:
		return

	var frames := PackedVector2Array()
	frames.resize(avail)
	var dt: float = 1.0 / MIX_RATE
	var chord: Array = CHORD_FREQS[_synth_chord_idx]
	var cur_layer: int = 4 if (boss != null and boss.is_defeated) else audio_layer

	if silence_drop_active:
		for i in range(avail):
			frames[i] = Vector2.ZERO
		_music_playback.push_buffer(frames)
		return

	for i in range(avail):
		_synth_time += dt
		var s: float = 0.0

		if _synth_kick_env > 0.001:
			_synth_kick_env = maxf(0.0, _synth_kick_env - dt * 5.2)
			var kf: float = 48.0 + _synth_kick_env * 82.0
			_synth_kick_phase += TAU * kf * dt
			s += sin(_synth_kick_phase) * _synth_kick_env * 0.28
		if _synth_beat_env > 0.001:
			_synth_beat_env = maxf(0.0, _synth_beat_env - dt * 18.0)
			s += sin(TAU * 920.0 * _synth_time) * _synth_beat_env * 0.08

		if cur_layer >= 2:
			var organ_sig: float = 0.0
			for ci in range(4):
				var f: float = float(chord[ci])
				var ph: float = _synth_organ_phases[ci] + TAU * f * dt
				_synth_organ_phases[ci] = ph
				organ_sig += sin(ph) * 0.55 + sin(ph * 2.0) * 0.26 + sin(ph * 3.0) * 0.12
			var organ_amp: float = 0.048 if not breathe_open_active else 0.032
			s += organ_sig * organ_amp

		if cur_layer >= 3:
			var str_sig: float = 0.0
			for si in range(3):
				var sf: float = float(chord[si + 1]) * 2.0
				var sp: float = _synth_string_phases[si] + TAU * sf * dt
				_synth_string_phases[si] = sp
				str_sig += sin(sp) * 0.5 + sin(sp * 1.004) * 0.5
			s += str_sig * 0.028

			_synth_step_timer += dt
			var arp_step: float = beat_duration * 0.5
			if _synth_step_timer >= arp_step:
				_synth_step_timer -= arp_step
				_synth_chime_freq = CHIME_ARP[_synth_arp_idx % CHIME_ARP.size()]
				_synth_arp_idx += 1
				_synth_chime_env = 1.0
			if _synth_chime_env > 0.001:
				_synth_chime_env = maxf(0.0, _synth_chime_env - dt * 4.0)
				_synth_chime_phase += TAU * _synth_chime_freq * dt
				s += (sin(_synth_chime_phase) * 0.7 + sin(_synth_chime_phase * 2.74) * 0.3) * _synth_chime_env * 0.11

		if cur_layer >= 4:
			var pedal_f: float = float(chord[0]) * 0.5
			s += sin(TAU * pedal_f * _synth_time) * 0.14
			s += sin(TAU * float(chord[3]) * 4.0 * _synth_time) * 0.032

		if _synth_forte_env > 0.001:
			_synth_forte_env = maxf(0.0, _synth_forte_env - dt * 0.65)
			var forte_notes: Array[float] = [146.83, 293.66, 369.99, 440.00]
			var fsig: float = 0.0
			for fi in range(4):
				var fph: float = _synth_forte_phases[fi] + TAU * forte_notes[fi] * dt
				_synth_forte_phases[fi] = fph
				fsig += sin(fph) * 0.55 + sin(fph * 2.0) * 0.32 + sin(fph * 3.0) * 0.13
			s += fsig * _synth_forte_env * 0.14

		# 4 类声波发波专属提示音（盲听秒区分动作！）
		if _cue_air_env > 0.001:
			_cue_air_env = maxf(0.0, _cue_air_env - dt * 2.4)
			_noise_seed = (_noise_seed * 1664525 + 1013904223) & 0x7FFFFFFF
			var wn: float = (float(_noise_seed) / 1073741824.0) - 1.0
			s += wn * _cue_air_env * 0.14
		if _cue_floor_env > 0.001:
			_cue_floor_env = maxf(0.0, _cue_floor_env - dt * 7.5)
			_cue_floor_phase += TAU * (1046.50 + _cue_floor_env * 280.0) * dt
			s += sin(_cue_floor_phase) * _cue_floor_env * 0.14
		if _cue_gold_env > 0.001:
			_cue_gold_env = maxf(0.0, _cue_gold_env - dt * 3.8)
			_cue_gold_phase += TAU * 293.66 * dt
			s += (sin(_cue_gold_phase) * 0.65 + sin(_cue_gold_phase * 2.0) * 0.35) * _cue_gold_env * 0.16
		if _cue_heavy_env > 0.001:
			_cue_heavy_env = maxf(0.0, _cue_heavy_env - dt * 2.6)
			_cue_heavy_phase += TAU * 146.83 * dt
			s += (sin(_cue_heavy_phase) * 0.55 + sin(_cue_heavy_phase * 1.5) * 0.45) * _cue_heavy_env * 0.22

		var out: float = clampf(s, -0.82, 0.82)
		frames[i] = Vector2(out, out)

	_music_playback.push_buffer(frames)


## ── 特效：反馈波环 & 金屑粒子 ──
func _spawn_wind_shear_vfx() -> void:
	if player == null:
		return
	var dir_to_bell: float = -1.0 if player.global_position.x >= 0.0 else 1.0
	for tilt in [-0.48, 0.48]:
		var wing := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.4, 0.16, 0.22)
		wing.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.84, 1.0, 1.0, 0.95)
		mat.emission_enabled = true
		mat.emission = Color(0.38, 0.94, 1.0)
		mat.emission_energy_multiplier = 3.8
		wing.material_override = mat
		wing.position = player.global_position + Vector3(dir_to_bell * 0.45, tilt * 0.42, 0.65)
		wing.rotation = Vector3(0.0, 0.0, tilt * dir_to_bell)
		add_child(wing)
		_wave_fx_vfx.append({
			"node": wing,
			"mat": mat,
			"t": 0.0,
			"dur": 0.28,
			"s0": 0.85,
			"s1": 1.65,
		})


func _spawn_wave_fx(color: Color, start_scale: float, end_scale: float, duration: float, y_pos: float) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.72
	tm.outer_radius = 0.92
	tm.rings = 32
	tm.ring_segments = 10
	ring.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.88)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	ring.material_override = mat
	ring.position = Vector3(0.0, y_pos, 0.55)
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	ring.scale = Vector3.ONE * start_scale
	add_child(ring)
	_wave_fx_vfx.append({
		"node": ring,
		"mat": mat,
		"t": 0.0,
		"dur": duration,
		"s0": start_scale,
		"s1": end_scale,
	})


func _tick_wave_fx_vfx(delta: float) -> void:
	var idx: int = _wave_fx_vfx.size() - 1
	while idx >= 0:
		var item: Dictionary = _wave_fx_vfx[idx]
		var t: float = float(item["t"]) + delta
		var dur: float = float(item["dur"])
		var node := item["node"] as MeshInstance3D
		if t >= dur or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_wave_fx_vfx.remove_at(idx)
		else:
			item["t"] = t
			var r: float = t / dur
			var sc: float = lerpf(float(item["s0"]), float(item["s1"]), r)
			node.scale = Vector3(sc, sc, 1.0)
			(item["mat"] as StandardMaterial3D).albedo_color.a = (1.0 - r) * 0.90
			_wave_fx_vfx[idx] = item
		idx -= 1


func _spawn_gold_dust_burst(count: int) -> void:
	var origin: Vector3 = boss.get_hit_center() if boss != null else Vector3(0.0, 5.5, 0.4)
	for _i in range(count):
		var mote := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.14
		sm.height = 0.28
		mote.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.88, 0.30, 0.95)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.84, 0.24)
		mat.emission_energy_multiplier = 3.2
		mote.material_override = mat
		mote.position = origin + Vector3(randf_range(-1.6, 1.6), randf_range(-0.8, 0.8), 0.7)
		add_child(mote)
		_dust_vfx.append({
			"node": mote,
			"mat": mat,
			"vel": Vector3(randf_range(-7.5, 7.5), randf_range(2.2, 8.8), 0.0),
			"t": 0.0,
			"dur": randf_range(0.65, 1.15),
		})


func _tick_dust_vfx(delta: float) -> void:
	var idx: int = _dust_vfx.size() - 1
	while idx >= 0:
		var d: Dictionary = _dust_vfx[idx]
		var t: float = float(d["t"]) + delta
		var dur: float = float(d["dur"])
		var node := d["node"] as MeshInstance3D
		if t >= dur or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_dust_vfx.remove_at(idx)
		else:
			d["t"] = t
			var vel := d["vel"] as Vector3
			vel.y -= 8.5 * delta
			node.position += vel * delta
			d["vel"] = vel
			(d["mat"] as StandardMaterial3D).albedo_color.a = clampf(1.0 - t / dur, 0.0, 1.0)
			_dust_vfx[idx] = d
		idx -= 1


## ── Boss / Player 回调 ──
func _on_boss_hp_changed(_hp_left: int, _max_hp_val: int, _phase_val: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase == 2:
		bpm = BPM_P2
		beat_duration = BEAT_DUR_P2
		phrase_beat_index = 0
		_beat_elapsed = 0.0
		breathe_open_active = false
		phrase_active = true
		_clear_all_waves()
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	_clear_all_waves()
	breathe_open_active = false
	silence_drop_active = false
	all_pipes_flash_timer = 4.0
	_wind_push_timer = 0.0
	_wind_brace_timer = 0.0
	_spawn_gold_dust_burst(28)
	_show_toast("✓ 通关！断音巨钟金缮愈合、柔和鸣响安息（按 R 再战）", Color(0.56, 0.98, 0.78))
	_refresh_boss_hud()


func _on_escape_entered(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = true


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
	if duration <= 0.0:
		return
	Engine.time_scale = 0.14
	get_tree().create_timer(duration, true, false, true).timeout.connect(func() -> void:
		if is_inside_tree():
			Engine.time_scale = 1.0
	)


func _on_respawn_flash() -> void:
	if flash_overlay != null:
		flash_overlay.color = Color(0.95, 0.97, 1.0, 0.55)


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	var base_pos := Vector3(0.0, 8.8, 28.0)
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var decay: float = _shake_timer / maxf(0.01, _shake_duration)
		var amp: float = _shake_strength * decay
		camera.position = base_pos + Vector3(randf_range(-amp, amp), randf_range(-amp, amp), 0.0)
	else:
		camera.position = base_pos
	var target_fov: float = 42.0 - _cam_fov_pulse * 3.4
	camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 12.0))


## ── HUD 构建与刷新 ──
func _build_hp_pips() -> void:
	if hp_row == null:
		return
	for c in hp_row.get_children():
		c.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 13)
		pip.color = Color(0.92, 0.35, 0.26)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _build_layer_chips() -> void:
	if layer_row == null:
		return
	for c in layer_row.get_children():
		c.queue_free()
	_layer_chips.clear()
	for i in range(LAYER_NAMES.size()):
		var lbl := Label.new()
		lbl.text = LAYER_NAMES[i] + (" →" if i < LAYER_NAMES.size() - 1 else "")
		lbl.add_theme_font_size_override("font_size", 13)
		if _sys_font != null:
			lbl.add_theme_font_override("font", _sys_font)
		layer_row.add_child(lbl)
		_layer_chips.append(lbl)


func _refresh_player_hud() -> void:
	if player == null:
		return
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.92, 0.35, 0.26) if i < player.hp else Color(0.22, 0.25, 0.32, 0.7)
	if energy_bar != null:
		energy_bar.max_value = maxf(1.0, player.max_normal_energy)
		energy_bar.value = player.normal_energy
	if energy_label != null:
		energy_label.text = "%d (常满)" % int(roundf(player.normal_energy))
	if combo_label != null:
		combo_label.text = "连击 %d (×%.1f) · 亮管 %d/16" % [beat_combo, get_combo_multiplier(beat_combo), 16 if all_pipes_flash_timer > 0.0 else lit_pipe_count]
	if gold_dust_label != null:
		gold_dust_label.text = "金屑 %d" % gold_dust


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
			boss_phase_label.text = "✓ 金缮圆满"
			boss_phase_label.add_theme_color_override("font_color", Color(0.56, 0.98, 0.78))
		elif boss.phase == 2:
			boss_phase_label.text = "P2 · 116 BPM"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.22))
		else:
			boss_phase_label.text = "P1 · 100 BPM"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.34))
	if phrase_label != null:
		if boss.is_defeated:
			phrase_label.text = "全 16 管共鸣安息"
		elif silence_drop_active:
			phrase_label.text = "静默屏息 0.5s!"
		elif breathe_open_active:
			phrase_label.text = "喘息降落 %.1fs (X/J 挥鞭 3 HP)" % maxf(0.0, breathe_timer)
		else:
			phrase_label.text = "乐句 %d / %d 拍 · %.0f BPM" % [mini(phrase_beat_index, PHRASE_BEATS), PHRASE_BEATS, bpm]
	if boss_state_label != null:
		boss_state_label.text = boss.get_state_display_text()
	if retry_button != null:
		retry_button.text = "R 秒重打 (%d/%d)" % [boss.hp, boss.max_hp]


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
