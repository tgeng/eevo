class_name AudioChime
extends Node

## 程序化音效合成器（零外部音频文件）
## 使用 Godot 内置 AudioStreamGenerator 实时合成：
## - 清脆小铜钟音（支持按 LB 哑钟立刻掐停！）
## - 弹反金鸣、撞铁墙、碎脆墙、橙墙回弹、吃金星、水母轻拍与铁球咯吱

const MIX_RATE: float = 44100.0
const BUFFER_LENGTH: float = 0.15

var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _phase: float = 0.0

# 当前正在响的主铜钟音（受 Y/K 开启与 LB/L 哑钟掐停控制）
var _chime_active: bool = false
var _chime_time: float = 0.0
var _chime_duration: float = 2.6
var _chime_muted_fade: float = 0.0
var _chime_gain: float = 0.0

# 短促一次性特效音列表（每项是 Dictionary）
var _voices: Array[Dictionary] = []


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.volume_db = -4.0
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = MIX_RATE
	stream.buffer_length = BUFFER_LENGTH
	_player.stream = stream
	add_child(_player)
	_player.play()
	var pb := _player.get_stream_playback()
	if pb is AudioStreamGeneratorPlayback:
		_playback = pb as AudioStreamGeneratorPlayback


func _exit_tree() -> void:
	_chime_active = false
	_voices.clear()
	_playback = null
	if _player != null:
		_player.stop()
		_player.stream = null


func _process(_delta: float) -> void:
	if _playback == null:
		return
	var available: int = _playback.get_frames_available()
	if available <= 0:
		return

	var frames := PackedVector2Array()
	frames.resize(available)
	var dt: float = 1.0 / MIX_RATE
	var has_sound: bool = _chime_active or _chime_muted_fade > 0.001 or not _voices.is_empty()

	if not has_sound:
		# 没声音时填静音帧，避免缓冲空转出现杂音或报错
		for i in range(available):
			frames[i] = Vector2.ZERO
		_playback.push_buffer(frames)
		return

	for i in range(available):
		var sample: float = 0.0
		_phase += dt

		# 1. 主铜钟音（多组泛音叠加，模拟温润金属小钟）
		if _chime_active or _chime_muted_fade > 0.001:
			_chime_time += dt
			var env: float = 0.0
			if _chime_active:
				# 敲击瞬间 4ms 起音，然后各泛音自然衰减
				var attack: float = minf(1.0, _chime_time / 0.004)
				env = attack * exp(-_chime_time * 1.45)
				if _chime_time >= _chime_duration:
					_chime_active = false
					_chime_gain = 0.0
				else:
					_chime_gain = env
			else:
				# LB 哑钟掐停：18ms 内平滑压归零，防爆音
				_chime_muted_fade = maxf(0.0, _chime_muted_fade - dt * 55.0)
				env = _chime_muted_fade * _chime_gain

			var base_f: float = 587.33 # D5，清脆明亮不刺耳
			var bell: float = (
				sin(TAU * base_f * _chime_time) * 0.52 * exp(-_chime_time * 0.9)
				+ sin(TAU * base_f * 2.0 * _chime_time) * 0.28 * exp(-_chime_time * 1.8)
				+ sin(TAU * base_f * 2.756 * _chime_time) * 0.20 * exp(-_chime_time * 2.8)
				+ sin(TAU * base_f * 4.07 * _chime_time) * 0.12 * exp(-_chime_time * 4.5)
				+ sin(TAU * base_f * 5.41 * _chime_time) * 0.06 * exp(-_chime_time * 7.0)
			)
			# 敲击瞬间的轻微铜锤碰声
			var strike: float = sin(TAU * 1950.0 * _chime_time) * exp(-_chime_time * 45.0) * 0.22
			sample += (bell * env + strike * (1.0 if _chime_active else _chime_muted_fade)) * 0.42

		# 2. 一次性短音效
		var idx: int = _voices.size() - 1
		while idx >= 0:
			var v: Dictionary = _voices[idx]
			var delay_left: float = float(v.get("delay", 0.0))
			if delay_left > 0.0:
				v["delay"] = maxf(0.0, delay_left - dt)
				_voices[idx] = v
				idx -= 1
				continue
			var vt: float = float(v["t"]) + dt
			var dur: float = float(v["dur"])
			if vt >= dur:
				_voices.remove_at(idx)
				idx -= 1
				continue
			v["t"] = vt
			var freq: float = lerpf(float(v["f0"]), float(v["f1"]), vt / dur)
			var ph: float = float(v["ph"]) + TAU * freq * dt
			v["ph"] = ph
			var decay: float = exp(-vt * float(v["decay"]))
			var atk: float = minf(1.0, vt / 0.003)
			var sig: float = 0.0
			var mode: String = String(v["mode"])
			if mode == "bell":
				sig = sin(ph) * 0.65 + sin(ph * 2.74) * 0.35
			elif mode == "steam":
				# 真实白噪经一阶低通滤波，柔和模拟蒸汽呼气（区别于金属刮擦 FM "noise"）
				var raw: float = randf_range(-1.0, 1.0)
				var lp: float = float(v.get("lp", 0.0))
				var cutoff: float = float(v.get("cutoff", 0.08))
				lp += (raw - lp) * cutoff
				v["lp"] = lp
				sig = lp * 2.2
			elif mode == "noise":
				var pseudo_noise: float = sin(ph * 1.7 + sin(vt * 9300.0) * 4.0)
				sig = pseudo_noise * 0.6 + sin(ph) * 0.4
			else:
				sig = sin(ph)
			sample += sig * atk * decay * float(v["amp"])
			_voices[idx] = v
			idx -= 1

		var clamped: float = clampf(sample, -0.85, 0.85)
		frames[i] = Vector2(clamped, clamped)

	_playback.push_buffer(frames)


## 敲响主铜钟（Y/K 键，0 耗蓝）
func play_chime(duration: float = 2.6) -> void:
	_chime_active = true
	_chime_time = 0.0
	_chime_duration = duration
	_chime_muted_fade = 1.0
	_chime_gain = 1.0


## 哑钟掐停：按下 LB 瞬间切断余音
func mute_chime() -> void:
	if _chime_active:
		_chime_active = false
		_chime_muted_fade = 1.0


## 精准弹反成功：清亮高金鸣
func play_parry_ding() -> void:
	_add_voice(880.0, 895.0, 0.55, 6.0, 0.30, "bell")
	_add_voice(1320.0, 1340.0, 0.42, 7.5, 0.20, "sine")


## 撞深炭铁墙：低沉闷响
func play_iron_clang() -> void:
	_add_voice(210.0, 118.0, 0.26, 16.0, 0.36, "bell")
	_add_voice(440.0, 260.0, 0.14, 24.0, 0.18, "noise")


## 碎穿乳白脆墙：清脆破裂
func play_brittle_shatter() -> void:
	_add_voice(1450.0, 620.0, 0.22, 18.0, 0.24, "noise")
	_add_voice(1180.0, 1680.0, 0.26, 12.0, 0.18, "bell")


## 橙色弹性墙 100% 弹回：弹润上扬音
func play_bounce_boing() -> void:
	_add_voice(240.0, 560.0, 0.22, 11.0, 0.28, "sine")
	_add_voice(480.0, 920.0, 0.14, 14.0, 0.12, "sine")


## 水母上冲：普通轻拍 vs 节奏奖励更清亮
func play_jelly_pulse(perfect: bool) -> void:
	if perfect:
		_add_voice(420.0, 840.0, 0.20, 12.0, 0.24, "bell")
	else:
		_add_voice(290.0, 510.0, 0.15, 16.0, 0.16, "sine")


## 铁球平地推方向滑稽咯吱晃
func play_wobble_creak() -> void:
	_add_voice(145.0, 175.0, 0.08, 30.0, 0.08, "noise")


## 红围巾三向鞭击：干脆利落的短促甩鞭呼啸
func play_whip_slash() -> void:
	_add_voice(760.0, 260.0, 0.12, 22.0, 0.20, "noise")
	_add_voice(520.0, 880.0, 0.09, 26.0, 0.12, "sine")


## 爆槽大招释放：厚重金钟共鸣冲击音
func play_ultimate_blast() -> void:
	_add_voice(196.0, 98.0, 0.48, 5.5, 0.34, "bell")
	_add_voice(587.33, 440.0, 0.42, 6.0, 0.24, "bell")


## 受伤 / 踩刺轻闷提示音
func play_hit() -> void:
	_add_voice(190.0, 92.0, 0.18, 18.0, 0.28, "noise")


## 收集金星 / 存档钟 / 回蓝球提示音
func play_star_pickup() -> void:
	_add_voice(659.25, 659.25, 0.22, 8.0, 0.20, "bell")
	_add_voice(987.77, 987.77, 0.34, 6.5, 0.22, "bell")


func play_orb_pickup() -> void:
	_add_voice(523.25, 783.99, 0.18, 13.0, 0.16, "sine")


func play_save_bell() -> void:
	_add_voice(440.0, 440.0, 0.85, 3.2, 0.22, "bell")
	_add_voice(659.25, 659.25, 0.65, 4.0, 0.14, "bell")


## Boss #1 铆钉滚筒兽：老火车头噗嗤蒸汽起步 / 蓄力喷汽
func play_beetle_steam_chug() -> void:
	_add_voice(0.0, 0.0, 0.11, 20.0, 0.16, "steam", 0.08, 0.0)


## Boss #1 铆钉滚筒兽：自行车小铜铃叮铃！（冲刺前摇）
func play_beetle_bell_ring() -> void:
	_add_voice(1568.0, 1580.0, 0.18, 14.0, 0.22, "bell", 0.08, 0.0)
	_add_voice(2093.0, 2100.0, 0.22, 12.0, 0.20, "bell", 0.08, 0.07)


## Boss #1 铆钉滚筒兽：黄铜厚箍绷断嘣锵！（背甲 2→1）
func play_brass_band_snap() -> void:
	_add_voice(420.0, 180.0, 0.20, 11.0, 0.28, "bell", 0.08, 0.0)
	_add_voice(1120.0, 680.0, 0.16, 14.0, 0.18, "sine", 0.08, 0.0)


## Boss #1 铆钉滚筒兽：空心白瓷盖碎裂（背甲 1→0 掀翻）
func play_porcelain_shatter() -> void:
	_add_voice(1380.0, 920.0, 0.14, 18.0, 0.24, "bell", 0.08, 0.0)
	_add_voice(1720.0, 1200.0, 0.18, 14.0, 0.20, "bell", 0.08, 0.02)


## Boss #1 铆钉滚筒兽：防撞耳咔哒砸锁底闸门
func play_beetle_ear_slam() -> void:
	_add_voice(180.0, 95.0, 0.30, 10.0, 0.30, "bell", 0.08, 0.0)
	_add_voice(0.0, 0.0, 0.16, 14.0, 0.18, "steam", 0.08, 0.0)


## Boss #1 铆钉滚筒兽：谢幕合格舒畅白汽长叹 + 温暖下行铜管双音
func play_beetle_pass_sigh() -> void:
	_add_voice(0.0, 0.0, 0.85, 2.6, 0.22, "steam", 0.045, 0.0)
	_add_voice(392.0, 329.0, 0.90, 2.4, 0.18, "sine", 0.08, 0.0)
	_add_voice(261.6, 220.0, 0.90, 2.4, 0.16, "sine", 0.08, 0.06)


## 弹球拨板：轻快清脆短铜拨声（约 0.15s，不发 2.6s 长钟余音）
func play_flipper_snap() -> void:
	_add_voice(740.0, 1280.0, 0.09, 26.0, 0.24, "bell", 0.08, 0.0)
	_add_voice(1480.0, 920.0, 0.14, 24.0, 0.16, "sine", 0.08, 0.01)


## 赤铜蘑菇撞柱：五声音阶逐级爬升清鸣（宫→商→角→徵→羽高八度）
func play_bumper_pentatonic(step: int) -> void:
	const SCALE: Array[float] = [
		523.25, # C5
		587.33, # D5
		659.25, # E5
		783.99, # G5
		880.00, # A5
		1046.50, # C6
		1174.66, # D6
		1318.51, # E6
		1567.98, # G6
		1760.00, # A6
	]
	var idx: int = clampi(step, 0, SCALE.size() - 1)
	var freq: float = SCALE[idx]
	_add_voice(freq, freq * 1.015, 0.22, 11.5, 0.24, "bell", 0.08, 0.0)
	_add_voice(freq * 2.0, freq * 2.0, 0.14, 16.0, 0.12, "sine", 0.08, 0.0)


## B+LB 重钟对撞爆弹：低八度厚铜钟 + 闷鼓底音震响
func play_heavy_clash_boom() -> void:
	_add_voice(196.0, 188.0, 0.72, 4.2, 0.38, "bell", 0.08, 0.0)
	_add_voice(110.0, 58.0, 0.34, 9.5, 0.34, "sine", 0.08, 0.0)
	_add_voice(587.33, 594.0, 0.48, 6.2, 0.22, "bell", 0.08, 0.02)


## 顶棚 JACKPOT 大奖钟：庆典式层叠金钟琶音
func play_jackpot_chime() -> void:
	_add_voice(523.25, 523.25, 0.45, 5.5, 0.22, "bell", 0.08, 0.00)
	_add_voice(659.25, 659.25, 0.45, 5.2, 0.22, "bell", 0.08, 0.06)
	_add_voice(783.99, 783.99, 0.50, 4.8, 0.24, "bell", 0.08, 0.12)
	_add_voice(1046.50, 1052.0, 0.85, 3.2, 0.30, "bell", 0.08, 0.18)
	_add_voice(1567.98, 1575.0, 0.75, 3.8, 0.20, "sine", 0.08, 0.22)


## 轻 LB 破钟警示：憋闷咔嚓裂响 + 低嗡提醒改按 B+LB
func play_guard_break_clack() -> void:
	_add_voice(360.0, 115.0, 0.18, 19.0, 0.30, "noise", 0.08, 0.0)
	_add_voice(155.0, 95.0, 0.26, 11.0, 0.28, "sine", 0.08, 0.03)


## 轨道发射炮筒开炮：低沉厚炮轰 + 蒸汽气压迸射 + 亮金哨音
func play_cannon_fire() -> void:
	_add_voice(165.0, 46.0, 0.44, 6.2, 0.42, "sine", 0.08, 0.0)
	_add_voice(0.0, 0.0, 0.32, 9.0, 0.30, "steam", 0.14, 0.0)
	_add_voice(520.0, 1280.0, 0.22, 10.5, 0.22, "bell", 0.08, 0.01)


func _add_voice(f0: float, f1: float, dur: float, decay: float, amp: float, mode: String, cutoff: float = 0.08, delay: float = 0.0) -> void:
	if _voices.size() >= 16:
		_voices.remove_at(0)
	_voices.append({
		"f0": f0,
		"f1": f1,
		"t": 0.0,
		"dur": dur,
		"decay": decay,
		"amp": amp,
		"ph": 0.0,
		"mode": mode,
		"cutoff": cutoff,
		"lp": 0.0,
		"delay": delay,
	})
