extends Node3D

## 14 · 音游大钟 Boss「断音巨钟」总控（全游戏唯一音游 Boss · D-20 / D-24）
## 场地：32m × 18m 星空管风琴大厅（X ∈ [-16, 16], Y ∈ [0, 18]）
## - 低重力 0.25g（gravity_strength = 8.5）+ 常驻通电区（player.in_power_zone = true）
## - 背景 16 根瓷白/黄铜巨型风琴管 + 教堂光束，随连击层级 0→4→8→12（鼓→风琴→弦乐→瓷铃）逐层点亮！
## - 纯程序化分层合成节拍引擎（AudioStreamGenerator，零外部音频文件！）：
##   P1 = 100 BPM (0.60s/拍) · P2 = 116 BPM (0.517s/拍) · P2 末段 0.5s 突降静默 → 全管齐鸣金色强奏！
## - 宽容判定 ±0.16s：琥珀环 LB (-5 HP) / 青蓝折箭 RB (-5 HP + 瞬时无敌) / 双金星 LB+RB or B+LB (-14/18/22 HP 点亮全 16 管)
## - 零软锁保障：每 12 拍乐句结束后必进 2.8s BREATHE_OPEN 喘息降落期，0 连击也能 X/J 挥鞭稳砍 3 HP/刀通关！

const HALL_MIN_X: float = -16.0
const HALL_MAX_X: float = 16.0
const HALL_HEIGHT: float = 18.0
const LOW_GRAVITY_STRENGTH: float = 8.5
const PLAYER_START_POS := Vector3(-7.0, 0.85, 0.0)
const ESCAPE_HOLD_DURATION: float = 0.60

const PIPE_COUNT: int = 16
const BPM_P1: float = 100.0
const BPM_P2: float = 116.0
const BEAT_DUR_P1: float = 60.0 / BPM_P1
const BEAT_DUR_P2: float = 60.0 / BPM_P2
const HIT_WINDOW: float = 0.16
const NOTE_LEAD_TIME: float = 1.90
const CHORD_UPGRADE_GRACE: float = 0.085
const PHRASE_BEATS: int = 12
const BREATHE_DURATION: float = 2.80
const SILENCE_DROP_DURATION: float = 0.50

const MIX_RATE: float = 44100.0
const MUSIC_BUFFER_LEN: float = 0.12

# 12 拍乐句谱面（拍号 0..11），保证留白可读、节奏渐进
const PHRASE_CHART_P1: Dictionary = {
	0: &"amber_lb",
	2: &"cyan_rb",
	4: &"amber_lb",
	6: &"cyan_rb",
	8: &"double_gold",
	10: &"amber_lb",
}
const PHRASE_CHART_P2: Dictionary = {
	0: &"amber_lb",
	1: &"cyan_rb",
	3: &"amber_lb",
	5: &"double_gold",
	6: &"cyan_rb",
	8: &"amber_lb",
	9: &"cyan_rb",
	10: &"double_gold",
}

const LAYER_NAMES: Array[String] = ["鼓", "风琴", "弦乐", "瓷铃"]
const LAYER_THRESHOLDS: Array[int] = [0, 4, 8, 12]

# 音游水平轨道渲染组件（纯 Vector 矢量绘制，高锐度零贴图依赖；全强类型字段避免 const 反射）
class BeatRibbonView extends Control:
	var sys_font: Font = null
	var lead_time: float = 1.90
	var hit_window: float = 0.16
	var breathe_duration: float = 2.80
	var beat_duration: float = 0.60
	var beat_phase: float = 0.0
	var breathe_open_active: bool = false
	var breathe_timer: float = 0.0
	var silence_drop_active: bool = false
	var active_notes: Array = []
	var judge_popup_text: String = ""
	var judge_popup_color: Color = Color(1.0, 0.88, 0.34)
	var judge_popup_timer: float = 0.0

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var reticle_x: float = 96.0
		var center_y: float = h * 0.52
		var track_right: float = w - 26.0
		var track_span: float = maxf(120.0, track_right - reticle_x)
		var pulse: float = maxf(0.0, 1.0 - beat_phase * 2.4)
		var draw_font: Font = sys_font if sys_font != null else ThemeDB.fallback_font

		# 背景玻璃条与主轨道线
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.055, 0.095, 0.84), true)
		draw_rect(Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)), Color(0.92, 0.74, 0.30, 0.55), false, 1.5)

		if breathe_open_active:
			var b_ratio: float = clampf(breathe_timer / maxf(0.01, breathe_duration), 0.0, 1.0)
			draw_rect(Rect2(Vector2(14.0, 12.0), Vector2((w - 28.0) * b_ratio, h - 24.0)), Color(0.28, 0.88, 0.74, 0.24), true)
			draw_string(draw_font, Vector2(w * 0.5 - 150.0, center_y + 6.0), "喘息破绽期 · 快靠近挥鞭 X/J (3 HP/刀!)", HORIZONTAL_ALIGNMENT_CENTER, 300.0, 16, Color(0.56, 1.0, 0.86))
			return

		if silence_drop_active:
			draw_rect(Rect2(Vector2(14.0, 12.0), Vector2(w - 28.0, h - 24.0)), Color(0.92, 0.96, 1.0, 0.14), true)
			draw_string(draw_font, Vector2(w * 0.5 - 110.0, center_y + 6.0), "静 默 蓄 鸣 ...", HORIZONTAL_ALIGNMENT_CENTER, 220.0, 18, Color(0.95, 0.97, 1.0))
			return

		# 主线与 ±0.16s 宽容判定窗口带
		draw_line(Vector2(reticle_x - 36.0, center_y), Vector2(track_right, center_y), Color(0.85, 0.76, 0.52, 0.32), 2.0)
		var win_px: float = (hit_window / maxf(0.1, lead_time)) * track_span
		draw_rect(Rect2(Vector2(reticle_x - win_px, center_y - 24.0), Vector2(win_px * 2.0, 48.0)), Color(1.0, 0.84, 0.32, 0.16 + pulse * 0.10), true)

		# 节拍竖刻度（让玩家直觉看到 BPM 流动）
		var bd: float = maxf(0.2, beat_duration)
		var t_tick: float = (1.0 - beat_phase) * bd
		while t_tick <= lead_time:
			var tx: float = reticle_x + (t_tick / maxf(0.1, lead_time)) * track_span
			draw_line(Vector2(tx, center_y - 12.0), Vector2(tx, center_y + 12.0), Color(0.92, 0.82, 0.56, 0.22), 1.5)
			t_tick += bd

		# 金钟准星（判定点）
		var ret_r: float = 21.0 + pulse * 4.5
		draw_circle(Vector2(reticle_x, center_y), ret_r + 4.0, Color(1.0, 0.84, 0.28, 0.20 + pulse * 0.24))
		draw_arc(Vector2(reticle_x, center_y), ret_r, 0.0, TAU, 36, Color(1.0, 0.86, 0.34, 0.96), 3.0)
		draw_arc(Vector2(reticle_x, center_y), 9.0, 0.0, TAU, 20, Color(1.0, 0.94, 0.68, 0.85), 1.6)

		# 绘制逼近的 3 种鲜明符号音符
		for n in active_notes:
			var dt_hit: float = float(n.get("time_until_hit", 0.0))
			if dt_hit > lead_time + 0.12 or dt_hit < -hit_window - 0.15:
				continue
			var nx: float = reticle_x + (dt_hit / maxf(0.1, lead_time)) * track_span
			var kind: StringName = StringName(n.get("kind", &"amber_lb"))
			var in_win: bool = absf(dt_hit) <= hit_window
			var pos := Vector2(nx, center_y)
			if kind == &"amber_lb":
				# 琥珀圆环 (LB)
				var r: float = 17.5 if in_win else 15.5
				draw_circle(pos, r, Color(0.28, 0.16, 0.04, 0.90))
				draw_arc(pos, r, 0.0, TAU, 28, Color(1.0, 0.72, 0.18, 1.0), 4.0 if in_win else 3.2)
				draw_string(draw_font, Vector2(nx - 14.0, center_y + 5.0), "LB", HORIZONTAL_ALIGNMENT_CENTER, 28.0, 12, Color(1.0, 0.90, 0.56))
			elif kind == &"cyan_rb":
				# 青蓝折箭 (RB)
				var d: float = 18.0 if in_win else 16.0
				var pts := PackedVector2Array([
					Vector2(nx - d * 0.85, center_y - d * 0.85),
					Vector2(nx + d * 0.95, center_y),
					Vector2(nx - d * 0.85, center_y + d * 0.85),
					Vector2(nx - d * 0.30, center_y),
				])
				draw_colored_polygon(pts, Color(0.24, 0.92, 1.0, 0.94))
				draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.86, 0.99, 1.0), 2.2)
				draw_string(draw_font, Vector2(nx - 18.0, center_y + 5.0), "RB", HORIZONTAL_ALIGNMENT_CENTER, 32.0, 11, Color(0.04, 0.12, 0.18))
			else:
				# 双金星 (LB+RB / B+LB)
				var outer_r: float = 23.0 if in_win else 20.5
				var star_pts := PackedVector2Array()
				for i in range(16):
					var ang: float = float(i) * TAU / 16.0 - PI * 0.5
					var rr: float = outer_r if i % 2 == 0 else outer_r * 0.48
					star_pts.append(pos + Vector2(cos(ang) * rr, sin(ang) * rr))
				draw_colored_polygon(star_pts, Color(1.0, 0.84, 0.24, 0.98))
				star_pts.append(star_pts[0])
				draw_polyline(star_pts, Color(1.0, 0.20, 0.16, 0.98), 2.8)
				draw_string(draw_font, Vector2(nx - 26.0, center_y + 4.0), "LB+RB", HORIZONTAL_ALIGNMENT_CENTER, 52.0, 10, Color(0.18, 0.06, 0.04))

		# 判定反馈浮字
		if judge_popup_timer > 0.0 and judge_popup_text != "":
			draw_string(draw_font, Vector2(reticle_x + 42.0, 20.0), judge_popup_text, HORIZONTAL_ALIGNMENT_LEFT, 360.0, 14, Color(judge_popup_color.r, judge_popup_color.g, judge_popup_color.b, clampf(judge_popup_timer * 2.0, 0.0, 1.0)))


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
@onready var ribbon_slot: Control = $HUD/RibbonWrap/RibbonSlot
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var phrase_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/PhraseLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton

# 公开状态与统计（供冒烟测试与 HUD 查询）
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
var active_notes: Array[Dictionary] = []
var last_judgement: StringName = &""
var last_damage_dealt: int = 0
var notes_hit: int = 0
var notes_missed: int = 0
var amber_hits: int = 0
var cyan_hits: int = 0
var double_hits: int = 0

var _beat_elapsed: float = 0.0
var _beat_phase: float = 0.0
var _next_note_id: int = 1
var _spawned_beats: Dictionary = {}
var _pending_chord_kind: StringName = &""
var _pending_chord_timer: float = 0.0
var _prev_lb: bool = false
var _prev_rb: bool = false
var _prev_b: bool = false
var _prev_retry_down: bool = false
var _player_in_escape_zone: bool = false
var _escape_hold_timer: float = 0.0
var _toast_timer: float = 0.0
var _judge_popup_text: String = ""
var _judge_popup_color: Color = Color(1.0, 0.88, 0.34)
var _judge_popup_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _anim_time: float = 0.0
var _forte_flash_timer: float = 0.0

# 16 根风琴管与教堂光束
var _pipe_mats: Array[StandardMaterial3D] = []
var _pipe_meshes: Array[MeshInstance3D] = []
var _pipe_glow_levels: Array[float] = []
var _beam_mats: Array[StandardMaterial3D] = []
var _rose_wheel: Node3D
var _wave_vfx: Array[Dictionary] = []
var _dust_vfx: Array[Dictionary] = []
var _hp_pips: Array[ColorRect] = []
var _layer_chips: Array[Label] = []
var _ribbon_view: BeatRibbonView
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
	_build_hp_pips()
	_build_layer_chips()
	_build_ribbon_view()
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

	_seed_initial_phrase_notes()
	_update_combo_layers()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("14 · 音游大钟（唯一音游 · 常满通电 0.25g）：LB 弹波 · RB 穿扫 · LB+RB/B+LB 双拍重锤！", Color(1.0, 0.88, 0.34))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_music_playback = null
	if _music_player != null:
		_music_player.stop()
		_music_player.stream = null


func _process(_delta: float) -> void:
	_fill_music_buffer()
	_sync_ribbon_view()


func _sync_ribbon_view() -> void:
	if _ribbon_view == null:
		return
	_ribbon_view.lead_time = NOTE_LEAD_TIME
	_ribbon_view.hit_window = HIT_WINDOW
	_ribbon_view.breathe_duration = BREATHE_DURATION
	_ribbon_view.beat_duration = beat_duration
	_ribbon_view.beat_phase = _beat_phase
	_ribbon_view.breathe_open_active = breathe_open_active
	_ribbon_view.breathe_timer = breathe_timer
	_ribbon_view.silence_drop_active = silence_drop_active
	_ribbon_view.active_notes = active_notes
	_ribbon_view.judge_popup_text = _judge_popup_text
	_ribbon_view.judge_popup_color = _judge_popup_color
	_ribbon_view.judge_popup_timer = _judge_popup_timer
	_ribbon_view.queue_redraw()


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_toast_timer = maxf(0.0, _toast_timer - delta)
	_judge_popup_timer = maxf(0.0, _judge_popup_timer - delta)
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

	# 确保常驻通电 + 低重力
	if player != null:
		if not player.in_power_zone:
			player.set_in_power_zone(true)
		if absf(player.gravity_strength - LOW_GRAVITY_STRENGTH) > 0.05:
			player.gravity_strength = LOW_GRAVITY_STRENGTH

	_poll_rhythm_input(delta)
	advance_rhythm_clock(delta)
	_tick_wave_vfx(delta)
	_tick_dust_vfx(delta)
	_update_organ_visuals(delta)
	_update_camera_shake(delta)
	_refresh_boss_hud()


## 对外暴露的节拍推进函数（真实帧与 headless 冒烟测试共用同一套逻辑！）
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
			all_pipes_flash_timer = 1.15
			_synth_forte_env = 1.0
			if boss != null:
				boss.set_silence_drop_visual(false)
				boss.trigger_forte_burst()
			if audio_chime != null:
				audio_chime.play_jackpot_chime()
			_spawn_gold_dust_burst(20)
			_show_toast("★ 全管齐鸣！金色强奏！", Color(1.0, 0.90, 0.36))
		return

	# 喘息降落期（零软锁保障：无伤害、无音符判定，X/J 挥鞭稳砍 3 HP！）
	if breathe_open_active:
		breathe_timer -= delta
		_beat_phase = fposmod(_beat_phase + delta / beat_duration, 1.0)
		if boss != null:
			boss.set_beat_pulse(_beat_phase, audio_layer, beat_combo)
		if breathe_timer <= 0.0:
			_exit_breathe_open()
		return

	# 推进节拍钟与乐句
	_beat_elapsed += delta
	while _beat_elapsed >= beat_duration:
		_beat_elapsed -= beat_duration
		_on_beat_tick()
	_beat_phase = clampf(_beat_elapsed / beat_duration, 0.0, 1.0)

	# 推进所有在途音符 & 检查漏拍 & 驱动 Boss 预告
	var best_tele_kind: StringName = &""
	var best_tele_strength: float = 0.0
	var idx: int = active_notes.size() - 1
	while idx >= 0:
		var note: Dictionary = active_notes[idx]
		var dt_hit: float = float(note["time_until_hit"]) - delta
		note["time_until_hit"] = dt_hit
		active_notes[idx] = note

		if dt_hit >= 0.0 and dt_hit <= beat_duration * 1.45:
			var s: float = clampf(1.0 - dt_hit / (beat_duration * 1.45), 0.0, 1.0)
			if s > best_tele_strength:
				best_tele_strength = s
				best_tele_kind = StringName(note["kind"])

		if dt_hit < -HIT_WINDOW:
			var missed_kind: StringName = StringName(note["kind"])
			active_notes.remove_at(idx)
			_on_note_missed(missed_kind)
		idx -= 1

	if boss != null:
		boss.set_beat_pulse(_beat_phase, audio_layer, beat_combo)
		boss.set_telegraph(best_tele_kind, best_tele_strength)

	# 乐句 12 拍全部播完且场上无在途音符 → 进入 2.8s BREATHE_OPEN！
	if phrase_beat_index >= PHRASE_BEATS and active_notes.is_empty():
		enter_breathe_open(BREATHE_DURATION)


func enter_breathe_open(duration: float = BREATHE_DURATION) -> void:
	if boss != null and boss.is_defeated:
		return
	phrase_active = false
	breathe_open_active = true
	breathe_timer = duration
	active_notes.clear()
	_pending_chord_kind = &""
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
	_seed_initial_phrase_notes()


func trigger_silence_drop() -> void:
	if silence_drop_active or (boss != null and boss.is_defeated):
		return
	silence_drop_triggered = true
	silence_drop_active = true
	silence_drop_timer = SILENCE_DROP_DURATION
	breathe_open_active = false
	active_notes.clear()
	_pending_chord_kind = &""
	_synth_kick_env = 0.0
	_synth_beat_env = 0.0
	_synth_chime_env = 0.0
	if boss != null:
		boss.set_silence_drop_visual(true)
	_show_toast("... 突降静默 0.5s ...", Color(0.88, 0.94, 1.0))


func _on_beat_tick() -> void:
	# 合成器每拍鼓点 + 和弦切换
	_synth_beat_env = 1.0
	if phrase_beat_index % 2 == 0:
		_synth_kick_env = 1.0
	if phrase_beat_index % 4 == 0:
		_synth_chord_idx = (_synth_chord_idx + 1) % CHORD_FREQS.size()

	# 预先生成 NOTE_LEAD_TIME 之后落点的音符（带去重，绝不重复生成同一拍！）
	var lookahead_beats: int = maxi(1, int(ceil(NOTE_LEAD_TIME / beat_duration)))
	var chart: Dictionary = PHRASE_CHART_P2 if (boss != null and boss.phase == 2) else PHRASE_CHART_P1
	var future_beat: int = phrase_beat_index + lookahead_beats
	if future_beat < PHRASE_BEATS and chart.has(future_beat) and not _spawned_beats.has(future_beat):
		_spawned_beats[future_beat] = true
		var kind: StringName = StringName(chart[future_beat])
		_spawn_note(kind, float(lookahead_beats) * beat_duration)

	phrase_beat_index += 1


func _seed_initial_phrase_notes() -> void:
	active_notes.clear()
	_spawned_beats.clear()
	var chart: Dictionary = PHRASE_CHART_P2 if (boss != null and boss.phase == 2) else PHRASE_CHART_P1
	var max_lead_beats: int = maxi(1, int(ceil(NOTE_LEAD_TIME / beat_duration)))
	for b in range(0, mini(PHRASE_BEATS, max_lead_beats)):
		if chart.has(b):
			_spawned_beats[b] = true
			_spawn_note(StringName(chart[b]), float(b + 1) * beat_duration)


func _spawn_note(kind: StringName, time_until_hit: float) -> Dictionary:
	var note := {
		"id": _next_note_id,
		"kind": kind,
		"time_until_hit": time_until_hit,
	}
	_next_note_id += 1
	active_notes.append(note)
	return note


## 供冒烟测试注入精确拍点的音符（走完全相同的 active_notes 队列与判定逻辑）
func spawn_note_for_test(kind: StringName, time_until_hit: float) -> Dictionary:
	return _spawn_note(kind, time_until_hit)


func _poll_rhythm_input(delta: float) -> void:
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
		_pending_chord_kind = &""
		_pending_chord_timer = 0.0
		return

	# 处理双手合按缓冲窗（85ms 内补按第二键，无痛升级为双金星重锤！）
	if _pending_chord_timer > 0.0:
		_pending_chord_timer -= delta
		if (hold_lb and hold_rb) or (hold_b and hold_lb):
			_pending_chord_kind = &""
			_pending_chord_timer = 0.0
			attempt_rhythm_action(&"double_gold")
			return
		elif _pending_chord_timer <= 0.0:
			var fallback_kind: StringName = _pending_chord_kind
			_pending_chord_kind = &""
			attempt_rhythm_action(fallback_kind)
			return

	# 同帧双按：LB+RB 或 B+LB 立即触发双拍重锤！
	if (just_lb and (hold_rb or hold_b)) or (just_rb and hold_lb) or (just_b and hold_lb):
		_pending_chord_kind = &""
		_pending_chord_timer = 0.0
		attempt_rhythm_action(&"double_gold")
		return

	if just_lb:
		if _is_nearest_note_double_in_window():
			_pending_chord_kind = &"amber_lb"
			_pending_chord_timer = CHORD_UPGRADE_GRACE
		else:
			attempt_rhythm_action(&"amber_lb")
	elif just_rb:
		if _is_nearest_note_double_in_window():
			_pending_chord_kind = &"cyan_rb"
			_pending_chord_timer = CHORD_UPGRADE_GRACE
		else:
			attempt_rhythm_action(&"cyan_rb")


func _is_nearest_note_double_in_window() -> bool:
	for n in active_notes:
		if StringName(n["kind"]) == &"double_gold" and absf(float(n["time_until_hit"])) <= HIT_WINDOW + 0.05:
			return true
	return false


## 统一音游判定函数（玩家实时输入 & 冒烟测试 100% 同路径）
func attempt_rhythm_action(kind: StringName) -> Dictionary:
	if boss == null or boss.is_defeated or breathe_open_active or silence_drop_active:
		return {"hit": false, "reason": &"inactive", "damage": 0}

	# 寻找最近且匹配类型的在途音符（±0.16s Ori 宽容判定窗！）
	var best_idx: int = -1
	var best_abs: float = INF
	for i in range(active_notes.size()):
		var n: Dictionary = active_notes[i]
		if StringName(n["kind"]) != kind:
			continue
		var adt: float = absf(float(n["time_until_hit"]))
		if adt <= HIT_WINDOW and adt < best_abs:
			best_abs = adt
			best_idx = i

	if best_idx < 0:
		# 没有匹配且落在窗口内的音符（不惩罚空挥，保留手感轻快）
		return {"hit": false, "reason": &"miss_window", "damage": 0}

	var hit_note: Dictionary = active_notes[best_idx]
	active_notes.remove_at(best_idx)
	notes_hit += 1
	var dmg: int = 0
	var applied: int = 0

	if boss != null:
		boss.trigger_clapper_strike(kind)

	match kind:
		&"amber_lb":
			dmg = 5
			amber_hits += 1
			beat_combo += 1
			max_combo = maxi(max_combo, beat_combo)
			_update_combo_layers()
			var dust_gain: int = 5 + audio_layer * 2
			gold_dust += dust_gain
			applied = boss.apply_rhythm_damage(dmg, &"amber_lb", "-%d 琥珀弹反!" % dmg, Color(1.0, 0.78, 0.24))
			_spawn_wave_vfx(Color(1.0, 0.74, 0.18), 1.4, 8.5, 0.35, 1.0)
			_spawn_gold_dust_burst(8)
			if audio_chime != null:
				audio_chime.play_parry_ding()
			_set_judge_popup("精准! LB -%d · +%d金屑" % [dmg, dust_gain], Color(1.0, 0.84, 0.28))
			last_judgement = &"amber_hit"

		&"cyan_rb":
			dmg = 5
			cyan_hits += 1
			beat_combo += 1
			max_combo = maxi(max_combo, beat_combo)
			_update_combo_layers()
			var dust_gain_c: int = 4 + audio_layer * 2
			gold_dust += dust_gain_c
			if player != null:
				var cur_inv: float = float(player.get("_invuln_timer"))
				player.set("_invuln_timer", maxf(cur_inv, 0.55))
			applied = boss.apply_rhythm_damage(dmg, &"cyan_rb", "-%d 穿波反击!" % dmg, Color(0.38, 0.96, 1.0))
			_spawn_wave_vfx(Color(0.34, 0.92, 1.0), 1.0, 12.0, 0.32, 2.1)
			if audio_chime != null:
				audio_chime.play_jelly_pulse(true)
			_set_judge_popup("闪穿! RB -%d · 无敌帧" % dmg, Color(0.40, 0.96, 1.0))
			last_judgement = &"cyan_hit"

		&"double_gold":
			var mult: float = get_combo_multiplier(beat_combo)
			dmg = int(roundf(14.0 * mult)) # ×1.0→14, ×1.3→18, ×1.6→22!
			double_hits += 1
			beat_combo += 2
			max_combo = maxi(max_combo, beat_combo)
			_update_combo_layers()
			all_pipes_flash_timer = 0.72
			var dust_gain_d: int = 12 + audio_layer * 3
			gold_dust += dust_gain_d
			applied = boss.apply_rhythm_damage(dmg, &"double_gold", "-%d 共鸣重锤! (×%.1f)" % [dmg, mult], Color(1.0, 0.90, 0.28))
			_spawn_wave_vfx(Color(1.0, 0.86, 0.26), 1.6, 15.0, 0.52, 2.2)
			_spawn_gold_dust_burst(18)
			if audio_chime != null:
				audio_chime.play_heavy_clash_boom()
			_set_judge_popup("★ 双拍重锤! -%d (×%.1f) 全16管齐亮!" % [dmg, mult], Color(1.0, 0.92, 0.34))
			last_judgement = &"double_hit"

	last_damage_dealt = applied
	_refresh_player_hud()
	return {
		"hit": true,
		"kind": kind,
		"delta_sec": float(hit_note["time_until_hit"]),
		"damage": dmg,
		"applied_damage": applied,
		"combo": beat_combo,
		"layer": audio_layer,
		"gold_dust": gold_dust,
	}


func _on_note_missed(kind: StringName) -> void:
	notes_missed += 1
	beat_combo = 0
	_update_combo_layers()
	last_judgement = &"miss"
	if boss != null:
		boss.trigger_clapper_strike(kind)

	var wave_col: Color = Color(0.92, 0.56, 0.16)
	var wave_y: float = 0.9
	if kind == &"cyan_rb":
		wave_col = Color(0.32, 0.80, 0.98)
		wave_y = 2.4
	elif kind == &"double_gold":
		wave_col = Color(1.0, 0.26, 0.20)
		wave_y = 1.6
	_spawn_wave_vfx(wave_col, 1.0, 14.5, 0.45, wave_y)
	_set_judge_popup("漏拍! 连击归零（喘息期仍可 X/J 砍！）", Color(1.0, 0.56, 0.44))

	# 温和擦伤 1 HP（绝不秒杀，不软锁）
	if player != null and not breathe_open_active and not silence_drop_active:
		var hit_it: bool = kind == &"double_gold"
		if kind == &"amber_lb" and player.is_on_floor():
			hit_it = true
		elif kind == &"cyan_rb" and player.global_position.y >= 1.1 and player.global_position.y <= 3.8:
			hit_it = true
		if hit_it:
			player.take_damage(1, Vector3(-1.0 if player.global_position.x <= 0.0 else 1.0, 0.45, 0.0), kind)
	_refresh_player_hud()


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
	active_notes.clear()
	last_judgement = &""
	last_damage_dealt = 0
	notes_hit = 0
	notes_missed = 0
	amber_hits = 0
	cyan_hits = 0
	double_hits = 0
	_beat_elapsed = 0.0
	_beat_phase = 0.0
	_pending_chord_kind = &""
	_pending_chord_timer = 0.0
	_forte_flash_timer = 0.0
	_judge_popup_text = ""
	_judge_popup_timer = 0.0
	_synth_kick_env = 0.0
	_synth_beat_env = 0.0
	_synth_chime_env = 0.0
	_synth_forte_env = 0.0
	_synth_chord_idx = 0
	for item in _wave_vfx:
		var m := item["node"] as Node
		if is_instance_valid(m):
			m.queue_free()
	_wave_vfx.clear()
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
	_seed_initial_phrase_notes()
	_update_combo_layers()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重置：120 HP · P1 100 BPM · 常满通电 0.25g！", Color(1.0, 0.88, 0.34))


## ── 场景建筑：32×18m 星空管风琴大厅 + 16 根瓷白/黄铜巨管 + 玫瑰花窗光轮 ──
func _build_cosmic_organ_hall() -> void:
	if decor_root == null:
		return

	# 星空背板星点（低饱和金青星尘）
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

	# 巨型玫瑰花窗光轮（在钟背后缓缓自转）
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

	# 16 根垂直瓷白 / 黄铜风琴巨管（按连击 4 层 4→8→12→16 从内到外逐层点亮！）
	_pipe_mats.clear()
	_pipe_meshes.clear()
	_pipe_glow_levels.clear()
	_beam_mats.clear()

	# 位置对称排布：idx 0..3 最内低音管（层1），4..7 次内（层2），8..11 中外（层3），12..15 最外高耸（层4）
	var pipe_offsets: Array[float] = [
		-3.2, 3.2, -4.6, 4.6, # Layer 1 (4 管)
		-6.0, 6.0, -7.4, 7.4, # Layer 2 (8 管)
		-8.9, 8.9, -10.3, 10.3, # Layer 3 (12 管)
		-11.8, 11.8, -13.3, 13.3, # Layer 4 (16 管)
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

		# 管口黄铜装饰唇边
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

		# 4 组大教堂竖向天光柱（随 4 个音乐层渐亮）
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
		if _forte_flash_timer > 0.0:
			flash_overlay.color = Color(1.0, 0.92, 0.56, clampf(_forte_flash_timer * 0.36, 0.0, 0.36))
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
		# 突降静默：绝对干净的 0.5s 静音缓冲！
		for i in range(avail):
			frames[i] = Vector2.ZERO
		_music_playback.push_buffer(frames)
		return

	for i in range(avail):
		_synth_time += dt
		var s: float = 0.0

		# Layer 1: 节拍鼓点 + 钟表木鱼（永远在响）
		if _synth_kick_env > 0.001:
			_synth_kick_env = maxf(0.0, _synth_kick_env - dt * 5.2)
			var kf: float = 48.0 + _synth_kick_env * 82.0
			_synth_kick_phase += TAU * kf * dt
			s += sin(_synth_kick_phase) * _synth_kick_env * 0.28
		if _synth_beat_env > 0.001:
			_synth_beat_env = maxf(0.0, _synth_beat_env - dt * 18.0)
			s += sin(TAU * 920.0 * _synth_time) * _synth_beat_env * 0.08

		# Layer 2 (combo >= 4): 温暖管风琴和弦长音
		if cur_layer >= 2:
			var organ_sig: float = 0.0
			for ci in range(4):
				var f: float = float(chord[ci])
				var ph: float = _synth_organ_phases[ci] + TAU * f * dt
				_synth_organ_phases[ci] = ph
				organ_sig += sin(ph) * 0.55 + sin(ph * 2.0) * 0.26 + sin(ph * 3.0) * 0.12
			var organ_amp: float = 0.048 if not breathe_open_active else 0.032
			s += organ_sig * organ_amp

		# Layer 3 (combo >= 8): 弦乐五度衬底 + 瓷铃琶音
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

		# Layer 4 (combo >= 12): 大教堂金色低音管 + 高八度光辉泛音
		if cur_layer >= 4:
			var pedal_f: float = float(chord[0]) * 0.5
			s += sin(TAU * pedal_f * _synth_time) * 0.14
			s += sin(TAU * float(chord[3]) * 4.0 * _synth_time) * 0.032

		# P2 静默后的全管金色强奏和弦
		if _synth_forte_env > 0.001:
			_synth_forte_env = maxf(0.0, _synth_forte_env - dt * 0.65)
			var forte_notes: Array[float] = [146.83, 293.66, 369.99, 440.00] # D major triumph forte!
			var fsig: float = 0.0
			for fi in range(4):
				var fph: float = _synth_forte_phases[fi] + TAU * forte_notes[fi] * dt
				_synth_forte_phases[fi] = fph
				fsig += sin(fph) * 0.55 + sin(fph * 2.0) * 0.32 + sin(fph * 3.0) * 0.13
			s += fsig * _synth_forte_env * 0.14

		var out: float = clampf(s, -0.82, 0.82)
		frames[i] = Vector2(out, out)

	_music_playback.push_buffer(frames)


## ── 特效：波环 & 金屑粒子 ──
func _spawn_wave_vfx(color: Color, start_scale: float, end_scale: float, duration: float, y_pos: float) -> void:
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
	_wave_vfx.append({
		"node": ring,
		"mat": mat,
		"t": 0.0,
		"dur": duration,
		"s0": start_scale,
		"s1": end_scale,
	})


func _tick_wave_vfx(delta: float) -> void:
	var idx: int = _wave_vfx.size() - 1
	while idx >= 0:
		var item: Dictionary = _wave_vfx[idx]
		var t: float = float(item["t"]) + delta
		var dur: float = float(item["dur"])
		var node := item["node"] as MeshInstance3D
		if t >= dur or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_wave_vfx.remove_at(idx)
		else:
			item["t"] = t
			var r: float = t / dur
			var sc: float = lerpf(float(item["s0"]), float(item["s1"]), r)
			node.scale = Vector3(sc, sc, 1.0)
			(item["mat"] as StandardMaterial3D).albedo_color.a = (1.0 - r) * 0.90
			_wave_vfx[idx] = item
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
		_seed_initial_phrase_notes()
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	active_notes.clear()
	breathe_open_active = false
	silence_drop_active = false
	all_pipes_flash_timer = 4.0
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


func _build_ribbon_view() -> void:
	if ribbon_slot == null:
		return
	_ribbon_view = BeatRibbonView.new()
	_ribbon_view.sys_font = _sys_font
	_ribbon_view.custom_minimum_size = Vector2(760, 74)
	_ribbon_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ribbon_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon_slot.add_child(_ribbon_view)
	_sync_ribbon_view()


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


func _set_judge_popup(text: String, color: Color) -> void:
	_judge_popup_text = text
	_judge_popup_color = color
	_judge_popup_timer = 1.05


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
