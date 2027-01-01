class_name BossOrgan
extends CharacterBody3D

## 14 · 音游大钟 Boss「断音巨钟」（#7 · 全游戏唯一音游 Boss，D-20 / D-24）
## 独立造型（绝不继承 TestEnemy）：
## - 悬吊于星空管风琴大厅中央的巨型裂纹瓷白钟-风琴复合体（高约 4.6m、宽约 5.2m）
## - 巨型黄铜摆锤钟舌随节拍钟实时摆动；双拍重锤蓄力时红激光锁定钟舌
## - 8 条金缮裂纹随 HP 降低由焦黑裂痕逐渐愈合为璀璨流金（0 HP 全线愈合、宁静安息）
## - 120 HP = 60 (P1 · 100 BPM) + 60 (P2 · 116 BPM) 硬锁转阶段！
## - 零软锁保障：每 12 拍乐句结束后自动进入 2.8s BREATHE_OPEN 喘息降落期，可 X/J 挥鞭稳削 3 HP/刀！

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal silence_drop_requested
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal defeated_signal

enum BossState {
	DORMANT,
	PLAYING_PHRASE,
	BREATHE_OPEN,
	PHASE_TRANSITION,
	SILENCE_DROP,
	DEFEATED,
}

const MAX_HP: int = 120
const PHASE_2_THRESHOLD: int = 60
const SILENCE_DROP_HP: int = 24

const BREATHE_WHIP_DAMAGE: int = 3
const OUTSIDE_WHIP_DAMAGE: int = 1
const AMBER_COUNTER_DAMAGE: int = 6
const AIR_COUNTER_DAMAGE: int = 5
const FLOOR_DODGE_DAMAGE: int = 3
const DOUBLE_BASE_DAMAGE: int = 14

const BELL_ACTIVE_Y: float = 6.6
const BELL_BREATHE_Y: float = 2.05
const BELL_DEFEATED_Y: float = 4.8

const HIT_HALF_EXTENTS_ACTIVE := Vector2(2.65, 2.25)
const HIT_HALF_EXTENTS_BREATHE := Vector2(2.85, 2.30)

var audio_chime: AudioChime = null

# 鸭子类型兼容字段（供 eevo_player.gd 读取，严禁更名！）
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var phase: int = 1
var is_defeated: bool = false
var permanently_defeated: bool = false
var is_grabbed: bool = false
var is_flung: bool = false
var stun_timer: float = 0.0
var is_telegraphing: bool = false
var is_parryable: bool = false
var attack_weight: StringName = &"light"

# 音游大钟专属状态
var state: BossState = BossState.DORMANT
var bell_world_y: float = BELL_ACTIVE_Y
var kintsugi_mend_ratio: float = 0.0
var clapper_angle: float = 0.0
var silence_drop_active: bool = false
var silence_drop_used: bool = false
var forte_glow_timer: float = 0.0
var last_damage_dealt: int = 0
var breathe_whip_hits: int = 0

var _anim_time: float = 0.0
var _hurt_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _phase_trans_timer: float = 0.0
var _telegraph_kind: StringName = &""
var _telegraph_strength: float = 0.0
var _strike_kick: float = 0.0
var _strike_dir: float = 1.0
var _bell_shiver: float = 0.0
var _crown_pipes: Array[MeshInstance3D] = []
var _crown_pipe_base_y: Array[float] = []
var _beat_phase: float = 0.0
var _beat_layer: int = 1
var _beat_combo: int = 0
var _defeat_halo_timer: float = 0.0
var _sys_font: SystemFont

# 3D 部件引用
var _bell_pivot: Node3D
var _clapper_pivot: Node3D
var _crown_ring: MeshInstance3D
var _porcelain_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _kintsugi_mats: Array[StandardMaterial3D] = []
var _kintsugi_meshes: Array[MeshInstance3D] = []
var _core_light: OmniLight3D
var _core_orb_mat: StandardMaterial3D
var _chain_l: MeshInstance3D
var _chain_r: MeshInstance3D
var _red_laser_l: MeshInstance3D
var _red_laser_r: MeshInstance3D
var _telegraph_ring: MeshInstance3D
var _telegraph_ring_mat: StandardMaterial3D
var _breathe_halo: MeshInstance3D
var _breathe_halo_mat: StandardMaterial3D
var _status_label: Label3D


func _ready() -> void:
	add_to_group(&"enemies")
	_sys_font = _create_cjk_font()
	_build_bell_visuals()
	global_position = Vector3(0.0, 0.0, 0.0)
	bell_world_y = BELL_ACTIVE_Y
	_sync_kintsugi_visuals()


func wake_up() -> void:
	if is_defeated:
		return
	state = BossState.PLAYING_PHRASE
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0


func reset_boss() -> void:
	hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	is_grabbed = false
	is_flung = false
	stun_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	state = BossState.PLAYING_PHRASE
	bell_world_y = BELL_ACTIVE_Y
	kintsugi_mend_ratio = 0.0
	clapper_angle = 0.0
	silence_drop_active = false
	silence_drop_used = false
	forte_glow_timer = 0.0
	last_damage_dealt = 0
	breathe_whip_hits = 0
	_hurt_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_phase_trans_timer = 0.0
	_telegraph_kind = &""
	_telegraph_strength = 0.0
	_strike_kick = 0.0
	_bell_shiver = 0.0
	_beat_phase = 0.0
	_beat_layer = 1
	_beat_combo = 0
	_defeat_halo_timer = 0.0
	global_position = Vector3(0.0, 0.0, 0.0)
	if _bell_pivot != null:
		_bell_pivot.position = Vector3(0.0, BELL_ACTIVE_Y, 0.0)
		_bell_pivot.rotation = Vector3.ZERO
	_sync_kintsugi_visuals()
	_update_visuals(0.016)
	hp_changed.emit(hp, max_hp, phase)


func force_retry_reset() -> void:
	reset_boss()


func set_breathe_open(active: bool, duration: float = 2.8) -> void:
	if is_defeated:
		return
	if active:
		state = BossState.BREATHE_OPEN
		stun_timer = maxf(duration, 0.1)
		is_telegraphing = false
		is_parryable = false
		_telegraph_kind = &""
		_telegraph_strength = 0.0
	else:
		if state == BossState.BREATHE_OPEN:
			state = BossState.PLAYING_PHRASE
		stun_timer = 0.0


func set_telegraph(kind: StringName, strength: float) -> void:
	if is_defeated or state == BossState.BREATHE_OPEN:
		_telegraph_kind = &""
		_telegraph_strength = 0.0
		is_telegraphing = false
		is_parryable = false
		return
	_telegraph_kind = kind
	_telegraph_strength = clampf(strength, 0.0, 1.0)
	is_telegraphing = strength > 0.15
	is_parryable = (kind == &"gold_ring" or kind == &"heavy_ring" or kind == &"amber_lb" or kind == &"double_gold") and strength > 0.15
	attack_weight = &"heavy" if (kind == &"heavy_ring" or kind == &"double_gold") else &"light"


func trigger_clapper_strike(kind: StringName) -> void:
	if is_defeated:
		return
	_strike_dir = -_strike_dir
	_strike_kick = 0.95 if (kind == &"heavy_ring" or kind == &"double_gold") else 0.60


func set_silence_drop_visual(active: bool) -> void:
	silence_drop_active = active
	if is_defeated:
		return
	if active:
		state = BossState.SILENCE_DROP
		silence_drop_used = true
		_telegraph_kind = &""
		_telegraph_strength = 0.0
		is_telegraphing = false
		is_parryable = false
	elif state == BossState.SILENCE_DROP:
		state = BossState.PLAYING_PHRASE


func trigger_forte_burst() -> void:
	forte_glow_timer = 1.6
	_strike_kick = 1.15
	camera_shake_requested.emit(0.32, 0.28)
	_spawn_bell_halo(Color(1.0, 0.88, 0.34), 13.5, 0.95)


func set_beat_pulse(phase01: float, layer: int, combo: int) -> void:
	_beat_phase = clampf(phase01, 0.0, 1.0)
	_beat_layer = clampi(layer, 1, 4)
	_beat_combo = maxi(0, combo)


func get_hit_center() -> Vector3:
	return Vector3(global_position.x, bell_world_y, 0.0)


func get_hit_half_extents() -> Vector2:
	if state == BossState.BREATHE_OPEN:
		return HIT_HALF_EXTENTS_BREATHE
	return HIT_HALF_EXTENTS_ACTIVE


func allows_safe_bounce() -> bool:
	return true


func get_state_display_text() -> String:
	match state:
		BossState.DEFEATED:
			return "金缮圆满 · 宁静余韵"
		BossState.SILENCE_DROP:
			return "静默屏息 · 蓄鸣!"
		BossState.BREATHE_OPEN:
			return "喘息降落! 按 X/J 挥鞭 (3 HP)"
		BossState.PHASE_TRANSITION:
			return "转阶段 · 提速 116 BPM!"
		BossState.PLAYING_PHRASE:
			if (_telegraph_kind == &"heavy_ring" or _telegraph_kind == &"double_gold") and _telegraph_strength > 0.2:
				return "红光重圈! B+LB / LB+RB!"
			if _telegraph_kind == &"air_wave" and _telegraph_strength > 0.2:
				return "青白气浪 · RB 顶风原地稳!"
			if _telegraph_kind == &"floor_wave" and _telegraph_strength > 0.2:
				return "贴地金波 · A 踩拍跃过!"
			if (_telegraph_kind == &"gold_ring" or _telegraph_kind == &"amber_lb") and _telegraph_strength > 0.2:
				return "暗金光圈 · LB 弹反震回!"
			return "P2 狂响曲 (116 BPM)" if phase == 2 else "P1 序奏曲 (100 BPM)"
		_:
			return "休眠中"


## 严格 5 参数兼容 eevo_player.gd 鸭子类型调用
func take_damage(amount: int, _hit_dir: Vector3, _cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated:
		return false
	if not ignore_cooldown and _hurt_cooldown > 0.0:
		return false

	var dmg: int = amount
	var label_txt: String = "-%d" % dmg
	var popup_col: Color = Color(1.0, 0.90, 0.42)

	if hit_source == &"whip":
		if state == BossState.BREATHE_OPEN:
			dmg = BREATHE_WHIP_DAMAGE
			breathe_whip_hits += 1
			label_txt = "-%d 喘息斩!" % dmg
			popup_col = Color(0.54, 0.98, 0.86)
		else:
			dmg = OUTSIDE_WHIP_DAMAGE
			label_txt = "-%d" % dmg
			popup_col = Color(0.92, 0.90, 0.82)

	var applied: int = _apply_damage_with_phase_gate(dmg)
	_hurt_cooldown = 0.14
	_hurt_flash_timer = 0.16
	last_damage_dealt = applied
	if audio_chime != null:
		if hit_source == &"whip" and state == BossState.BREATHE_OPEN:
			audio_chime.play_parry_ding()
		else:
			audio_chime.play_iron_clang()
	if applied > 0:
		_spawn_popup(label_txt, popup_col)
		camera_shake_requested.emit(0.11, 0.08)
	_check_post_damage_transitions()
	return applied > 0


## 音游对拍反击统一入口（不受普通挥鞭冷却影响）
func apply_rhythm_damage(amount: int, source: StringName, popup_text: String, color: Color) -> int:
	if is_defeated:
		return 0
	var applied: int = _apply_damage_with_phase_gate(amount)
	last_damage_dealt = applied
	_hurt_flash_timer = 0.22 if source == &"double_gold" else 0.14
	if source == &"heavy_ring" or source == &"double_gold":
		_strike_kick = 1.05
		_bell_shiver = 1.0
		hitstop_requested.emit(0.055)
		camera_shake_requested.emit(0.28, 0.20)
		_spawn_bell_halo(Color(1.0, 0.84, 0.28), 11.2, 0.65)
	elif source == &"gold_ring" or source == &"amber_lb":
		_bell_shiver = 0.55
		camera_shake_requested.emit(0.15, 0.10)
		_spawn_bell_halo(Color(1.0, 0.72, 0.22), 6.2, 0.40)
	elif source == &"air_wave" or source == &"cyan_rb":
		_bell_shiver = 0.42
		camera_shake_requested.emit(0.13, 0.09)
		_spawn_bell_halo(Color(0.38, 0.94, 1.0), 6.5, 0.40)
	elif source == &"floor_wave":
		_bell_shiver = 0.28
		camera_shake_requested.emit(0.08, 0.06)
		_spawn_bell_halo(Color(0.95, 0.96, 0.82), 4.8, 0.32)
	if applied > 0:
		_spawn_popup(popup_text, color)
	_check_post_damage_transitions()
	return applied


func _apply_damage_with_phase_gate(raw_dmg: int) -> int:
	var old_hp: int = hp
	var next_hp: int = maxi(0, hp - maxi(0, raw_dmg))
	# P1 跨 60 HP 硬锁转阶段，保证绝不一口气跳过 P2 116 BPM + 静默高潮！
	if phase == 1 and next_hp < PHASE_2_THRESHOLD:
		next_hp = PHASE_2_THRESHOLD
	hp = next_hp
	var applied: int = old_hp - hp
	kintsugi_mend_ratio = clampf(1.0 - float(hp) / float(max_hp), 0.0, 1.0)
	_sync_kintsugi_visuals()
	hp_changed.emit(hp, max_hp, phase)
	return applied


func _check_post_damage_transitions() -> void:
	if hp <= 0 and not is_defeated:
		_trigger_defeat()
		return
	if phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
		return
	if phase == 2 and not silence_drop_used and hp <= SILENCE_DROP_HP and state != BossState.SILENCE_DROP:
		silence_drop_requested.emit()


func _enter_phase_2() -> void:
	phase = 2
	_phase_trans_timer = 1.05
	state = BossState.PHASE_TRANSITION
	_telegraph_kind = &""
	_telegraph_strength = 0.0
	is_telegraphing = false
	is_parryable = false
	_spawn_bell_halo(Color(1.0, 0.46, 0.22), 11.8, 0.72)
	camera_shake_requested.emit(0.28, 0.24)
	boss_feedback.emit("P2 开启！断音巨钟加速至 116 BPM（金缮裂纹已愈合过半）", Color(1.0, 0.72, 0.26))
	phase_changed.emit(2)
	hp_changed.emit(hp, max_hp, phase)


func _trigger_defeat() -> void:
	is_defeated = true
	permanently_defeated = true
	state = BossState.DEFEATED
	stun_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	silence_drop_active = false
	_telegraph_kind = &""
	_telegraph_strength = 0.0
	kintsugi_mend_ratio = 1.0
	forte_glow_timer = 2.0
	_sync_kintsugi_visuals()
	_spawn_bell_halo(Color(1.0, 0.90, 0.48), 14.0, 1.35)
	_spawn_bell_halo(Color(0.56, 0.98, 0.78), 9.6, 1.05)
	if audio_chime != null:
		audio_chime.play_jackpot_chime()
	defeated_signal.emit()
	hp_changed.emit(0, max_hp, phase)


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hurt_cooldown = maxf(0.0, _hurt_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	forte_glow_timer = maxf(0.0, forte_glow_timer - delta)
	_strike_kick = maxf(0.0, _strike_kick - delta * 3.8)
	_bell_shiver = maxf(0.0, _bell_shiver - delta * 2.8)

	if state == BossState.BREATHE_OPEN:
		stun_timer = maxf(0.1, stun_timer - delta)
	elif state == BossState.PHASE_TRANSITION:
		_phase_trans_timer -= delta
		if _phase_trans_timer <= 0.0:
			state = BossState.PLAYING_PHRASE

	var target_y: float = BELL_ACTIVE_Y
	if is_defeated:
		target_y = BELL_DEFEATED_Y + sin(_anim_time * 1.4) * 0.24
		_defeat_halo_timer += delta
		if _defeat_halo_timer >= 2.2:
			_defeat_halo_timer = 0.0
			_spawn_bell_halo(Color(1.0, 0.90, 0.46), 8.2, 1.3)
	elif state == BossState.BREATHE_OPEN:
		target_y = BELL_BREATHE_Y + sin(_anim_time * 3.0) * 0.08
	elif state == BossState.SILENCE_DROP:
		target_y = BELL_ACTIVE_Y - 0.55
	else:
		target_y = BELL_ACTIVE_Y + sin(_anim_time * 2.2) * 0.28 + sin(_beat_phase * PI) * 0.14

	bell_world_y = lerpf(bell_world_y, target_y, minf(1.0, delta * (6.2 if state == BossState.BREATHE_OPEN else 4.2)))

	# 钟舌随节拍钟平滑摆动（静默期静止屏息，胜利后温和垂落）
	var target_clapper: float = 0.0
	if is_defeated:
		target_clapper = sin(_anim_time * 0.9) * 0.05
	elif state == BossState.SILENCE_DROP:
		target_clapper = 0.0
	elif state == BossState.BREATHE_OPEN:
		target_clapper = sin(_anim_time * 2.1) * 0.10
	else:
		var swing_amp: float = 0.24 + float(_beat_layer) * 0.06
		if _telegraph_kind == &"heavy_ring" or _telegraph_kind == &"double_gold":
			swing_amp = 0.58 * (0.5 + 0.5 * _telegraph_strength)
		target_clapper = sin(_beat_phase * TAU) * swing_amp + _strike_kick * 0.42 * _strike_dir

	clapper_angle = lerpf(clapper_angle, target_clapper, minf(1.0, delta * 14.0))
	_update_visuals(delta)


func _build_bell_visuals() -> void:
	_bell_pivot = Node3D.new()
	_bell_pivot.name = "BellPivot"
	_bell_pivot.position = Vector3(0.0, BELL_ACTIVE_Y, 0.0)
	add_child(_bell_pivot)

	_porcelain_mat = StandardMaterial3D.new()
	_porcelain_mat.albedo_color = Color(0.95, 0.93, 0.89)
	_porcelain_mat.roughness = 0.30
	_porcelain_mat.metallic = 0.08

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = Color(0.86, 0.66, 0.26)
	_brass_mat.metallic = 0.82
	_brass_mat.roughness = 0.26
	_brass_mat.emission_enabled = true
	_brass_mat.emission = Color(0.94, 0.72, 0.26)
	_brass_mat.emission_energy_multiplier = 0.25

	var dark_core_mat := StandardMaterial3D.new()
	dark_core_mat.albedo_color = Color(0.10, 0.11, 0.15)
	dark_core_mat.roughness = 0.72

	# 主体巨型瓷白倒钟（三段渐宽 + 厚黄铜裙边）
	var upper_dome := MeshInstance3D.new()
	var dome_mesh := CylinderMesh.new()
	dome_mesh.top_radius = 1.05
	dome_mesh.bottom_radius = 1.65
	dome_mesh.height = 1.45
	dome_mesh.radial_segments = 28
	upper_dome.mesh = dome_mesh
	upper_dome.position = Vector3(0.0, 1.35, 0.0)
	upper_dome.material_override = _porcelain_mat
	_bell_pivot.add_child(upper_dome)

	var mid_body := MeshInstance3D.new()
	var mid_mesh := CylinderMesh.new()
	mid_mesh.top_radius = 1.62
	mid_mesh.bottom_radius = 2.15
	mid_mesh.height = 1.85
	mid_mesh.radial_segments = 28
	mid_body.mesh = mid_mesh
	mid_body.position = Vector3(0.0, -0.15, 0.0)
	mid_body.material_override = _porcelain_mat
	_bell_pivot.add_child(mid_body)

	var skirt := MeshInstance3D.new()
	var skirt_mesh := CylinderMesh.new()
	skirt_mesh.top_radius = 2.10
	skirt_mesh.bottom_radius = 2.68
	skirt_mesh.height = 0.85
	skirt_mesh.radial_segments = 32
	skirt.mesh = skirt_mesh
	skirt.position = Vector3(0.0, -1.35, 0.0)
	skirt.material_override = _porcelain_mat
	_bell_pivot.add_child(skirt)

	# 钟口黄铜厚唇环 + 钟顶冠冕风琴音栓环
	var lip_ring := MeshInstance3D.new()
	var lip_mesh := TorusMesh.new()
	lip_mesh.inner_radius = 2.38
	lip_mesh.outer_radius = 2.74
	lip_mesh.rings = 32
	lip_mesh.ring_segments = 14
	lip_ring.mesh = lip_mesh
	lip_ring.position = Vector3(0.0, -1.72, 0.0)
	lip_ring.material_override = _brass_mat
	_bell_pivot.add_child(lip_ring)

	_crown_ring = MeshInstance3D.new()
	var crown_mesh := TorusMesh.new()
	crown_mesh.inner_radius = 0.85
	crown_mesh.outer_radius = 1.18
	crown_mesh.rings = 24
	crown_mesh.ring_segments = 12
	_crown_ring.mesh = crown_mesh
	_crown_ring.position = Vector3(0.0, 2.15, 0.0)
	_crown_ring.material_override = _brass_mat
	_bell_pivot.add_child(_crown_ring)

	# 钟肩 6 根迷你冠冕风琴小管（强化“钟-风琴”复合轮廓 + 受击跃动反馈）
	_crown_pipes.clear()
	_crown_pipe_base_y.clear()
	for i in range(6):
		var angle: float = lerpf(-0.95, 0.95, float(i) / 5.0)
		var p_h: float = 1.25 + (1.0 - absf(angle)) * 0.95
		var pipe := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.14
		pm.bottom_radius = 0.16
		pm.height = p_h
		pm.radial_segments = 12
		pipe.mesh = pm
		var base_y: float = 2.05 + p_h * 0.35
		pipe.position = Vector3(sin(angle) * 1.48, base_y, -0.35 + cos(angle) * 0.15)
		pipe.material_override = _brass_mat
		_bell_pivot.add_child(pipe)
		_crown_pipes.append(pipe)
		_crown_pipe_base_y.append(base_y)

	# 8 条金缮裂纹（kintsugi seams，随 HP 降低由焦裂暗缝变为愈合流金！）
	_kintsugi_mats.clear()
	_kintsugi_meshes.clear()
	for i in range(8):
		var seam_mat := StandardMaterial3D.new()
		seam_mat.albedo_color = Color(0.18, 0.12, 0.10)
		seam_mat.metallic = 0.65
		seam_mat.roughness = 0.32
		seam_mat.emission_enabled = true
		seam_mat.emission = Color(0.82, 0.24, 0.14)
		seam_mat.emission_energy_multiplier = 0.35
		_kintsugi_mats.append(seam_mat)

		var seam := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.09, 1.35 + (i % 3) * 0.35, 0.10)
		seam.mesh = sm
		var frac: float = float(i) / 7.0
		var x_pos: float = lerpf(-1.55, 1.55, frac)
		var y_pos: float = -0.35 + (0.65 if i % 2 == 0 else -0.45)
		var z_front: float = sqrt(maxf(0.25, 2.02 * 2.02 - x_pos * x_pos * 0.72))
		seam.position = Vector3(x_pos, y_pos, z_front * 0.92)
		seam.rotation = Vector3(0.0, 0.0, (-0.38 if i % 2 == 0 else 0.42) + sin(float(i) * 1.7) * 0.18)
		seam.material_override = seam_mat
		_bell_pivot.add_child(seam)
		_kintsugi_meshes.append(seam)

	# 钟口内腔暗影 + 中央共鸣光眸
	var cavity := MeshInstance3D.new()
	var cav_mesh := CylinderMesh.new()
	cav_mesh.top_radius = 1.60
	cav_mesh.bottom_radius = 2.25
	cav_mesh.height = 0.42
	cav_mesh.radial_segments = 24
	cavity.mesh = cav_mesh
	cavity.position = Vector3(0.0, -1.60, 0.0)
	cavity.material_override = dark_core_mat
	_bell_pivot.add_child(cavity)

	_core_orb_mat = StandardMaterial3D.new()
	_core_orb_mat.albedo_color = Color(1.0, 0.76, 0.28)
	_core_orb_mat.emission_enabled = true
	_core_orb_mat.emission = Color(1.0, 0.68, 0.20)
	_core_orb_mat.emission_energy_multiplier = 1.8
	var core_orb := MeshInstance3D.new()
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.42
	orb_mesh.height = 0.84
	core_orb.mesh = orb_mesh
	core_orb.position = Vector3(0.0, 0.25, 2.02)
	core_orb.material_override = _core_orb_mat
	_bell_pivot.add_child(core_orb)

	_core_light = OmniLight3D.new()
	_core_light.position = Vector3(0.0, -0.5, 2.8)
	_core_light.light_color = Color(1.0, 0.80, 0.36)
	_core_light.light_energy = 2.1
	_core_light.omni_range = 14.0
	_bell_pivot.add_child(_core_light)

	# 巨型黄铜摆锤钟舌
	_clapper_pivot = Node3D.new()
	_clapper_pivot.name = "ClapperPivot"
	_clapper_pivot.position = Vector3(0.0, -0.65, 0.0)
	_bell_pivot.add_child(_clapper_pivot)

	var rod := MeshInstance3D.new()
	var rod_mesh := CylinderMesh.new()
	rod_mesh.top_radius = 0.10
	rod_mesh.bottom_radius = 0.12
	rod_mesh.height = 2.25
	rod.mesh = rod_mesh
	rod.position = Vector3(0.0, -1.12, 0.0)
	rod.material_override = _brass_mat
	_clapper_pivot.add_child(rod)

	var striker := MeshInstance3D.new()
	var striker_mesh := SphereMesh.new()
	striker_mesh.radius = 0.56
	striker_mesh.height = 1.12
	striker.mesh = striker_mesh
	striker.position = Vector3(0.0, -2.28, 0.0)
	striker.material_override = _brass_mat
	_clapper_pivot.add_child(striker)

	# 悬吊双链（从天花板连至钟冠，实时缩放长度）
	var chain_mat := StandardMaterial3D.new()
	chain_mat.albedo_color = Color(0.42, 0.36, 0.24)
	chain_mat.metallic = 0.85
	chain_mat.roughness = 0.42
	for side in [-1, 1]:
		var chain := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.09
		cm.bottom_radius = 0.09
		cm.height = 1.0
		chain.mesh = cm
		chain.material_override = chain_mat
		add_child(chain)
		if side < 0:
			_chain_l = chain
		else:
			_chain_r = chain

	# 双拍 D-83 红激光汇聚线
	var laser_mat := StandardMaterial3D.new()
	laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	laser_mat.albedo_color = Color(1.0, 0.22, 0.16, 0.85)
	laser_mat.emission_enabled = true
	laser_mat.emission = Color(1.0, 0.18, 0.12)
	laser_mat.emission_energy_multiplier = 4.5
	for side in [-1, 1]:
		var beam := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.06
		bm.bottom_radius = 0.06
		bm.height = 12.0
		beam.mesh = bm
		beam.position = Vector3(float(side) * 2.1, -3.5, 1.35)
		beam.rotation = Vector3(0.0, 0.0, float(side) * -0.30)
		beam.material_override = laser_mat
		beam.visible = false
		_bell_pivot.add_child(beam)
		if side < 0:
			_red_laser_l = beam
		else:
			_red_laser_r = beam

	# 钟口预警光环
	_telegraph_ring_mat = StandardMaterial3D.new()
	_telegraph_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_telegraph_ring_mat.albedo_color = Color(1.0, 0.82, 0.26, 0.0)
	_telegraph_ring_mat.emission_enabled = true
	_telegraph_ring_mat.emission = Color(1.0, 0.82, 0.26)
	_telegraph_ring_mat.emission_energy_multiplier = 3.2
	_telegraph_ring = MeshInstance3D.new()
	var tr_mesh := TorusMesh.new()
	tr_mesh.inner_radius = 2.65
	tr_mesh.outer_radius = 2.95
	tr_mesh.rings = 32
	tr_mesh.ring_segments = 10
	_telegraph_ring.mesh = tr_mesh
	_telegraph_ring.position = Vector3(0.0, -1.72, 0.25)
	_telegraph_ring.material_override = _telegraph_ring_mat
	_telegraph_ring.visible = false
	_bell_pivot.add_child(_telegraph_ring)

	# 喘息期金绿破绽环
	_breathe_halo_mat = StandardMaterial3D.new()
	_breathe_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_breathe_halo_mat.albedo_color = Color(0.45, 0.98, 0.84, 0.72)
	_breathe_halo_mat.emission_enabled = true
	_breathe_halo_mat.emission = Color(0.45, 0.98, 0.84)
	_breathe_halo_mat.emission_energy_multiplier = 2.6
	_breathe_halo = MeshInstance3D.new()
	var bh_mesh := TorusMesh.new()
	bh_mesh.inner_radius = 2.95
	bh_mesh.outer_radius = 3.18
	bh_mesh.rings = 36
	bh_mesh.ring_segments = 10
	_breathe_halo.mesh = bh_mesh
	_breathe_halo.position = Vector3(0.0, 0.0, 0.5)
	_breathe_halo.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_breathe_halo.material_override = _breathe_halo_mat
	_breathe_halo.visible = false
	_bell_pivot.add_child(_breathe_halo)

	# 头顶中文提示 Label3D
	_status_label = Label3D.new()
	_status_label.position = Vector3(0.0, 3.65, 0.65)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.font_size = 34
	_status_label.pixel_size = 0.012
	_status_label.outline_size = 7
	_status_label.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	if _sys_font != null:
		_status_label.font = _sys_font
	_status_label.visible = false
	_bell_pivot.add_child(_status_label)


func _sync_kintsugi_visuals() -> void:
	var m: float = kintsugi_mend_ratio
	var seam_col: Color = Color(0.18, 0.12, 0.10).lerp(Color(1.0, 0.84, 0.30), m)
	var seam_em: Color = Color(0.86, 0.24, 0.14).lerp(Color(1.0, 0.86, 0.34), m)
	for i in range(_kintsugi_mats.size()):
		var mat := _kintsugi_mats[i]
		mat.albedo_color = seam_col
		mat.emission = seam_em
		mat.emission_energy_multiplier = lerpf(0.35, 3.8 if is_defeated else 2.6, m)
		if i < _kintsugi_meshes.size():
			var w: float = lerpf(0.85, 1.85, m)
			_kintsugi_meshes[i].scale = Vector3(w, 1.0, lerpf(1.0, 1.35, m))

	if _core_orb_mat != null:
		if is_defeated:
			_core_orb_mat.albedo_color = Color(0.56, 0.98, 0.78)
			_core_orb_mat.emission = Color(0.46, 0.98, 0.74)
			_core_orb_mat.emission_energy_multiplier = 3.6
		elif phase == 2:
			_core_orb_mat.albedo_color = Color(1.0, 0.56, 0.24)
			_core_orb_mat.emission = Color(1.0, 0.44, 0.18)
			_core_orb_mat.emission_energy_multiplier = 2.6
		else:
			_core_orb_mat.albedo_color = Color(1.0, 0.76, 0.28)
			_core_orb_mat.emission = Color(1.0, 0.68, 0.20)
			_core_orb_mat.emission_energy_multiplier = 1.8


func _update_visuals(delta: float) -> void:
	if _bell_pivot == null:
		return
	var shiver_x: float = sin(_anim_time * 54.0) * _bell_shiver * 0.22
	_bell_pivot.position = Vector3(global_position.x + shiver_x, bell_world_y, 0.0)
	_bell_pivot.rotation.z = clapper_angle * -0.14 + shiver_x * 0.12
	if _clapper_pivot != null:
		_clapper_pivot.rotation.z = clapper_angle
	# 钟顶迷你风琴管随拍点与受击抖动跃起
	var beat_hop: float = maxf(0.0, 1.0 - _beat_phase * 2.6) * 0.16
	for ci in range(_crown_pipes.size()):
		var cp := _crown_pipes[ci]
		if cp != null:
			var wave_hop: float = sin(_anim_time * 28.0 + float(ci) * 0.9) * _bell_shiver * 0.24
			cp.position.y = _crown_pipe_base_y[ci] + beat_hop * (0.6 if ci % 2 == 0 else 1.0) + maxf(0.0, wave_hop)
			var sy: float = 1.0 + _bell_shiver * 0.18 + beat_hop * 0.65
			cp.scale = Vector3(1.0, sy, 1.0)

	# 更新悬吊双链长度连接天花板 y=18.2
	var top_y: float = 18.2
	var attach_y: float = bell_world_y + 2.15
	var len_y: float = maxf(0.4, top_y - attach_y)
	if _chain_l != null:
		_chain_l.position = Vector3(-0.92, attach_y + len_y * 0.5, -0.1)
		_chain_l.scale = Vector3(1.0, len_y, 1.0)
	if _chain_r != null:
		_chain_r.position = Vector3(0.92, attach_y + len_y * 0.5, -0.1)
		_chain_r.scale = Vector3(1.0, len_y, 1.0)

	# 瓷身受击闪光 / 静默暗沉 / 金缮大强奏闪耀
	if _porcelain_mat != null:
		if _hurt_flash_timer > 0.0:
			_porcelain_mat.emission_enabled = true
			_porcelain_mat.emission = Color(1.0, 0.94, 0.62)
			_porcelain_mat.emission_energy_multiplier = 2.2
		elif is_defeated or forte_glow_timer > 0.0:
			_porcelain_mat.emission_enabled = true
			_porcelain_mat.emission = Color(1.0, 0.88, 0.44)
			_porcelain_mat.emission_energy_multiplier = 1.15 if is_defeated else clampf(forte_glow_timer * 0.9, 0.0, 1.5)
		elif state == BossState.SILENCE_DROP:
			_porcelain_mat.emission_enabled = true
			_porcelain_mat.emission = Color(0.28, 0.34, 0.46)
			_porcelain_mat.emission_energy_multiplier = 0.25
		else:
			_porcelain_mat.emission_enabled = false

	if _brass_mat != null:
		var pulse_e: float = 0.28 + sin(_beat_phase * PI) * (0.25 + float(_beat_layer) * 0.14)
		if is_defeated:
			pulse_e = 1.35 + sin(_anim_time * 2.0) * 0.25
		elif forte_glow_timer > 0.0:
			pulse_e = 2.4
		elif state == BossState.SILENCE_DROP:
			pulse_e = 0.08
		_brass_mat.emission_energy_multiplier = pulse_e

	if _core_light != null:
		if is_defeated:
			_core_light.light_color = Color(0.62, 0.98, 0.78)
			_core_light.light_energy = 3.2
		elif state == BossState.SILENCE_DROP:
			_core_light.light_color = Color(0.82, 0.88, 1.0)
			_core_light.light_energy = 0.6
		else:
			_core_light.light_color = Color(1.0, 0.82, 0.36)
			_core_light.light_energy = 1.9 + float(_beat_layer) * 0.45 + (1.8 if forte_glow_timer > 0.0 else 0.0)

	var show_red_laser: bool = (_telegraph_kind == &"heavy_ring" or _telegraph_kind == &"double_gold") and _telegraph_strength > 0.15 and state == BossState.PLAYING_PHRASE
	if _red_laser_l != null:
		_red_laser_l.visible = show_red_laser
	if _red_laser_r != null:
		_red_laser_r.visible = show_red_laser

	if _telegraph_ring != null:
		var show_tele: bool = _telegraph_strength > 0.08 and state == BossState.PLAYING_PHRASE
		_telegraph_ring.visible = show_tele
		if show_tele:
			var s: float = lerpf(1.38, 0.96, _telegraph_strength)
			_telegraph_ring.scale = Vector3(s, 1.0, s)
			var tc: Color = Color(1.0, 0.76, 0.22)
			if _telegraph_kind == &"air_wave" or _telegraph_kind == &"cyan_rb":
				tc = Color(0.32, 0.94, 1.0)
			elif _telegraph_kind == &"floor_wave":
				tc = Color(0.98, 0.95, 0.76)
			elif _telegraph_kind == &"heavy_ring" or _telegraph_kind == &"double_gold":
				tc = Color(1.0, 0.28, 0.22)
			_telegraph_ring_mat.albedo_color = Color(tc.r, tc.g, tc.b, _telegraph_strength * 0.92)
			_telegraph_ring_mat.emission = tc

	if _breathe_halo != null:
		_breathe_halo.visible = state == BossState.BREATHE_OPEN
		if _breathe_halo.visible:
			var bs: float = 1.0 + 0.08 * sin(_anim_time * 10.0)
			_breathe_halo.scale = Vector3(bs, bs, 1.0)
			_breathe_halo.rotation.z += delta * 0.9

	if _status_label != null:
		if is_defeated:
			_status_label.text = "金缮圆满 · 宁静余韵"
			_status_label.modulate = Color(0.56, 0.98, 0.78)
			_status_label.visible = true
		elif state == BossState.BREATHE_OPEN:
			_status_label.text = "喘息! 快挥鞭 X/J (3 HP)"
			_status_label.modulate = Color(0.54, 0.98, 0.86)
			_status_label.visible = true
		elif state == BossState.SILENCE_DROP:
			_status_label.text = "静默..."
			_status_label.modulate = Color(0.86, 0.92, 1.0)
			_status_label.visible = true
		elif (_telegraph_kind == &"heavy_ring" or _telegraph_kind == &"double_gold") and _telegraph_strength > 0.2:
			_status_label.text = "红光重圈! B+LB / LB+RB"
			_status_label.modulate = Color(1.0, 0.36, 0.28)
			_status_label.visible = true
		elif _telegraph_kind == &"air_wave" and _telegraph_strength > 0.2:
			_status_label.text = "青白气浪 · RB 顶风!"
			_status_label.modulate = Color(0.42, 0.95, 1.0)
			_status_label.visible = true
		elif _telegraph_kind == &"floor_wave" and _telegraph_strength > 0.2:
			_status_label.text = "贴地波 · 跳!"
			_status_label.modulate = Color(0.98, 0.96, 0.76)
			_status_label.visible = true
		else:
			_status_label.visible = false


func _spawn_bell_halo(color: Color, target_scale: float, duration: float) -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.82
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 10
	ring.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.90)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.2
	ring.material_override = mat
	ring.top_level = true
	parent_node.add_child(ring)
	ring.global_position = Vector3(global_position.x, bell_world_y - 0.8, 0.6)
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(target_scale, target_scale, 1.0), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(ring.queue_free)


func _spawn_popup(text: String, color: Color) -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 42
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 7
	lbl.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	lbl.modulate = color
	if _sys_font != null:
		lbl.font = _sys_font
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = Vector3(global_position.x + randf_range(-0.6, 0.6), bell_world_y + 2.4, 1.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.15, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.85).set_delay(0.28)
	tw.chain().tween_callback(lbl.queue_free)


func _create_cjk_font() -> SystemFont:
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
