class_name BossBilliards
extends CharacterBody3D

## A4 Boss「星盘司球翁」（F7 · 永久 0.0g 失重斯诺克台球厅版）
## 独立老物件剪影：浮空星盘铜老翁 + 双层反向旋转浑天仪金环 + 翡翠绒遮光罩 + 黄铜单片放大镜 + 一对可伸缩羊脂玉球杆！
## 性格反差：与 F6 铆钉滚筒兽（1.0g 吵闹狂欢）彻底相反——儒雅安静、一杆定胜负！
##
## 数值与阶段（72 HP = 36 + 36 硬锁转阶段）：
## - P1（72 -> 36 HP）：开局摆出 1 母球 + 6 彩玉球 + 1 锁封黑 8 球
## - 转阶段触发 P2（36 HP）：「重摆残局」，再摆出 4 颗彩玉球（4×8=32 HP -> 留 4 HP，正好让黑 8 亮金 20 HP 核爆清台！）
## - 彩玉球入袋：8 HP（2.2s 内连袋暴击 12 HP！）；清光彩球后黑 8 亮金解锁，进任意袋 = 20 HP 核爆清台！
##
## 四大招式（循环节奏：玉杆点射 -> 直线清台扫杆 -> 玉杆点射 -> 蓄力弧线重推，P2 转阶段插播「重摆残局」）：
## 1. 玉杆点射（JADE_SHOT）：发出可吞可反吐的星玉弹（EnemyProjectile，can_swallow = true）
## 2. 直线清台扫杆（CUE_SWEEP_LIGHT）：闪亮金横扫预警，0 耗轻 LB 直接弹反震晕 1.8s，接 X/J 每刀 2 HP！
## 3. 蓄力弧线重推（HEAVY_ARC_PUSH）：绯红重蓄力预警，B+LB 重钟弹反直接把母球轰成 28 m/s 超级破阵球！
## 4. 重摆残局（RE_RACK）：P2 半血时轻叩玉杆，优雅补上一轮新彩玉球残局！

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal re_rack_requested(ball_count: int)
signal jade_orb_fired(origin: Vector3, dir: Vector3)
signal heavy_arc_parried(launch_dir: Vector3)
signal sweep_parried()
signal defeated_signal()
signal boss_feedback(message: String, color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)

enum BossState {
	DORMANT,
	IDLE_DRIFT,
	JADE_TELEGRAPH,
	JADE_SHOT,
	SWEEP_TELEGRAPH,
	SWEEP_ACTIVE,
	HEAVY_TELEGRAPH,
	HEAVY_CHARGE,
	RE_RACK,
	STUNNED,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 72
const PHASE_2_THRESHOLD: int = 36
const COLOR_BALL_DMG: int = 8
const COLOR_COMBO_DMG: int = 12
const BLACK8_DMG: int = 20
const P2_RERACK_COUNT: int = 4

# 球厅安全悬浮边界（26m × 14m，离四边库留足空间不遮挡球袋）
const FLOAT_MIN_X: float = -10.2
const FLOAT_MAX_X: float = 10.2
const FLOAT_MIN_Y: float = 2.0
const FLOAT_MAX_Y: float = 11.8
const HIT_HALF_EXTENTS := Vector2(1.05, 1.18)

const MOVE_CYCLE: Array[StringName] = [
	&"JADE_SHOT",
	&"CUE_SWEEP_LIGHT",
	&"JADE_SHOT",
	&"HEAVY_ARC_PUSH",
]

# 招式时长与速度参数
const JADE_TELEGRAPH_P1: float = 0.62
const JADE_TELEGRAPH_P2: float = 0.50
const JADE_ORB_SPEED_P1: float = 10.2
const JADE_ORB_SPEED_P2: float = 12.2

const SWEEP_TELEGRAPH_P1: float = 0.65
const SWEEP_TELEGRAPH_P2: float = 0.52
const SWEEP_ACTIVE_DUR: float = 0.34
const SWEEP_SPEED: float = 15.5
const SWEEP_PARRY_STUN: float = 1.80

const HEAVY_TELEGRAPH_P1: float = 0.92
const HEAVY_TELEGRAPH_P2: float = 0.78
const HEAVY_CHARGE_DUR: float = 0.56
const HEAVY_CHARGE_SPEED_P1: float = 19.5
const HEAVY_CHARGE_SPEED_P2: float = 22.8

# 对外鸭子类型契约（与 eevo_player.gd 完全兼容，绝不 extends TestEnemy）
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var phase: int = 1
var is_defeated: bool = false
var permanently_defeated: bool = false
var is_telegraphing: bool = false
var is_parryable: bool = false
var is_grabbed: bool = false
var is_flung: bool = false
var stun_timer: float = 0.0
var attack_weight: StringName = &"light"

var audio_chime: AudioChime = null
var state: BossState = BossState.IDLE_DRIFT
var jade_shots_fired: int = 0
var sweep_count: int = 0
var heavy_push_count: int = 0
var re_rack_count: int = 0
var last_damage_source: StringName = &""
var action_history: Array[StringName] = []

var _player_ref: Node3D = null
var _home_pos := Vector3(7.6, 7.0, 0.0)
var _facing: float = -1.0
var _state_timer: float = 0.0
var _state_duration: float = 1.0
var _anim_time: float = 0.0
var _hurt_flash_timer: float = 0.0
var _hit_cooldown: float = 0.0
var _next_action_idx: int = 0
var _target_drift_pos := Vector3(7.6, 7.0, 0.0)
var _charge_dir := Vector3.LEFT
var _jade_orbs_left: int = 0
var _jade_shot_cd: float = 0.0
var _arc_phase: float = 0.0
var _chalk_puff_done: bool = false
var _pending_p2_rerack: bool = false
var _sys_font: SystemFont = null

# 纯几何老物件模型节点（零外部美术依赖）
var _visual_root: Node3D = null
var _body_pivot: Node3D = null
var _ring_outer: Node3D = null
var _ring_inner: Node3D = null
var _monocle_pivot: Node3D = null
var _cue_left: Node3D = null
var _cue_right: Node3D = null
var _aim_sight_mesh: MeshInstance3D = null
var _aim_sight_mat: StandardMaterial3D = null
var _heavy_ring: MeshInstance3D = null
var _brass_mat: StandardMaterial3D = null
var _emerald_mat: StandardMaterial3D = null
var _monocle_mat: StandardMaterial3D = null
var _prompt_label: Label3D = null
var _defeat_label: Label3D = null


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	axis_lock_linear_z = true
	_sys_font = _create_cjk_font()
	_build_astrolabe_elder_visuals()
	_enter_state(BossState.IDLE_DRIFT, 1.55)
	hp_changed.emit(hp, max_hp, phase)


func set_player_ref(p: Node3D) -> void:
	_player_ref = p


## ── 对外鸭子类型契约 ──
func get_hit_center() -> Vector3:
	return Vector3(global_position.x, global_position.y, 0.0)


func get_hit_half_extents() -> Vector2:
	return HIT_HALF_EXTENTS


func get_attack_weight() -> StringName:
	return attack_weight


func allows_safe_bounce() -> bool:
	return not is_defeated


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 0.0, "grant_overcharge": true}


func get_state_label() -> String:
	match state:
		BossState.DORMANT: return "待机观测"
		BossState.IDLE_DRIFT: return "星盘踱步（X/J 可打 · 靠近球瞄准）"
		BossState.JADE_TELEGRAPH: return "玉杆擦粉 · 准备点射（LB 可吞）"
		BossState.JADE_SHOT: return "玉杆点射！（LB 吞弹→2次反库）"
		BossState.SWEEP_TELEGRAPH: return "亮金横扫预警！（轻 LB 弹反晕 1.8s）"
		BossState.SWEEP_ACTIVE: return "直线清台扫杆！"
		BossState.HEAVY_TELEGRAPH: return "蓄力弧线重推！（B+LB 重钟顶飞母球！）"
		BossState.HEAVY_CHARGE: return "重推冲锋！（按住 B+LB！）"
		BossState.RE_RACK: return "重摆残局 · 补齐彩玉阵"
		BossState.STUNNED: return "破绽失衡！（X/J 每刀 2 HP！）"
		BossState.PHASE_TRANSITION: return "P2 星盘转轨 · 残局重摆中"
		BossState.DEFEATED: return "已俯首致意（失重练球台已开放）"
	return "星盘司球翁"


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_update_visuals(delta)

	if is_defeated or state == BossState.DEFEATED:
		velocity = Vector3.ZERO
		return

	if state == BossState.DORMANT:
		velocity = Vector3.ZERO
		return

	_state_timer = maxf(0.0, _state_timer - delta)

	match state:
		BossState.IDLE_DRIFT:
			_process_idle_drift(delta)
		BossState.JADE_TELEGRAPH:
			_process_jade_telegraph(delta)
		BossState.JADE_SHOT:
			_process_jade_shot(delta)
		BossState.SWEEP_TELEGRAPH:
			_process_sweep_telegraph(delta)
		BossState.SWEEP_ACTIVE:
			_process_sweep_active(delta)
		BossState.HEAVY_TELEGRAPH:
			_process_heavy_telegraph(delta)
		BossState.HEAVY_CHARGE:
			_process_heavy_charge(delta)
		BossState.RE_RACK:
			_process_re_rack(delta)
		BossState.STUNNED:
			_process_stunned(delta)
		BossState.PHASE_TRANSITION:
			_process_phase_transition(delta)

	_clamp_to_table()


func _process_idle_drift(delta: float) -> void:
	_face_player()
	var target := _target_drift_pos + Vector3(0.0, sin(_anim_time * 1.4) * 0.65, 0.0)
	global_position = global_position.lerp(target, minf(1.0, delta * 2.2))
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		var mv: StringName = _pick_next_attack()
		action_history.append(mv)
		match mv:
			&"JADE_SHOT":
				_start_jade_shot()
			&"CUE_SWEEP_LIGHT":
				_start_sweep_telegraph()
			&"HEAVY_ARC_PUSH":
				_start_heavy_telegraph()
			_:
				_start_jade_shot()


## 轮转选择下一招（不连续重复同一招，保持舒缓优雅的“静→亮→静→重”节奏）
func _pick_next_attack() -> StringName:
	var mv: StringName = MOVE_CYCLE[_next_action_idx % MOVE_CYCLE.size()]
	_next_action_idx += 1
	return mv


func _start_jade_shot() -> void:
	_face_player()
	_chalk_puff_done = false
	_jade_orbs_left = 2 if phase >= 2 else 1
	_jade_shot_cd = 0.0
	var dur: float = JADE_TELEGRAPH_P2 if phase >= 2 else JADE_TELEGRAPH_P1
	_enter_state(BossState.JADE_TELEGRAPH, dur)
	attack_weight = &"light"
	is_telegraphing = true
	is_parryable = false
	_show_prompt("擦粉 · 玉杆点射（LB 吞弹）", Color(0.46, 0.96, 0.88))


func _process_jade_telegraph(delta: float) -> void:
	_face_player()
	if not _chalk_puff_done and _state_timer <= _state_duration * 0.65:
		_chalk_puff_done = true
		_spawn_chalk_puff()
	global_position = global_position.lerp(_target_drift_pos, minf(1.0, delta * 2.0))
	if _state_timer <= 0.0:
		_enter_state(BossState.JADE_SHOT, 0.65 if phase >= 2 else 0.42)
		is_telegraphing = false


func _process_jade_shot(delta: float) -> void:
	_jade_shot_cd -= delta
	if _jade_orbs_left > 0 and _jade_shot_cd <= 0.0:
		_jade_orbs_left -= 1
		_jade_shot_cd = 0.28
		_fire_single_jade_orb()
	if _state_timer <= 0.0 and _jade_orbs_left <= 0:
		_pick_new_drift_spot()
		_enter_state(BossState.IDLE_DRIFT, 1.45 if phase >= 2 else 1.75)


func _fire_single_jade_orb() -> void:
	jade_shots_fired += 1
	var origin: Vector3 = get_hit_center() + Vector3(_facing * 1.15, 0.0, 0.0)
	var target_pos: Vector3 = _player_ref.global_position if is_instance_valid(_player_ref) else Vector3(-6.0, 7.0, 0.0)
	var dir := Vector3(target_pos.x - origin.x, target_pos.y - origin.y, 0.0)
	if dir.length_squared() < 0.01:
		dir = Vector3(_facing, 0.0, 0.0)
	dir = dir.normalized()
	# P2 第 2 颗略微偏角 8° 增加立体感
	if phase >= 2 and _jade_orbs_left == 0:
		dir = dir.rotated(Vector3.BACK, deg_to_rad(8.0 * (-1.0 if (jade_shots_fired % 2 == 0) else 1.0)))

	var parent_node: Node = get_parent()
	if parent_node != null:
		var proj := EnemyProjectile.new()
		proj.name = "StarJadeOrb_%d" % jade_shots_fired
		proj.can_swallow = true
		proj.owner_enemy = self
		proj.hit_source = &"jade_orb"

		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.36
		col.shape = sph
		proj.add_child(col)

		var mesh_inst := MeshInstance3D.new()
		mesh_inst.name = "OrbMesh"
		var sph_m := SphereMesh.new()
		sph_m.radius = 0.34
		sph_m.height = 0.68
		mesh_inst.mesh = sph_m
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.28, 0.96, 0.80)
		mat.roughness = 0.14
		mat.emission_enabled = true
		mat.emission = Color(0.24, 0.92, 0.78)
		mat.emission_energy_multiplier = 2.4
		mesh_inst.set_surface_override_material(0, mat)
		proj.add_child(mesh_inst)

		parent_node.add_child(proj)
		proj.global_position = origin
		var spd: float = JADE_ORB_SPEED_P2 if phase >= 2 else JADE_ORB_SPEED_P1
		proj.velocity = dir * spd

	jade_orb_fired.emit(origin, dir)


func _start_sweep_telegraph() -> void:
	_face_player()
	sweep_count += 1
	var target_pos: Vector3 = _player_ref.global_position if is_instance_valid(_player_ref) else Vector3(0.0, 7.0, 0.0)
	_charge_dir = Vector3(target_pos.x - global_position.x, target_pos.y - global_position.y, 0.0)
	if _charge_dir.length_squared() < 0.01:
		_charge_dir = Vector3(_facing, 0.0, 0.0)
	_charge_dir = _charge_dir.normalized()

	var dur: float = SWEEP_TELEGRAPH_P2 if phase >= 2 else SWEEP_TELEGRAPH_P1
	_enter_state(BossState.SWEEP_TELEGRAPH, dur)
	attack_weight = &"light"
	is_telegraphing = true
	is_parryable = true
	_show_prompt("轻 LB 弹反清台扫杆！", Color(1.0, 0.90, 0.34))


func _process_sweep_telegraph(_delta: float) -> void:
	if _state_timer <= 0.0:
		_enter_state(BossState.SWEEP_ACTIVE, SWEEP_ACTIVE_DUR)
		attack_weight = &"light"
		is_telegraphing = true
		is_parryable = true


func _process_sweep_active(delta: float) -> void:
	velocity = _charge_dir * SWEEP_SPEED
	global_position += velocity * delta
	if _state_timer <= 0.0:
		is_telegraphing = false
		is_parryable = false
		velocity = Vector3.ZERO
		_pick_new_drift_spot()
		_enter_state(BossState.IDLE_DRIFT, 1.35 if phase >= 2 else 1.65)


func _start_heavy_telegraph() -> void:
	_face_player()
	heavy_push_count += 1
	_chalk_puff_done = false
	_arc_phase = 0.0
	var target_pos: Vector3 = _player_ref.global_position if is_instance_valid(_player_ref) else Vector3(0.0, 7.0, 0.0)
	_charge_dir = Vector3(target_pos.x - global_position.x, target_pos.y - global_position.y, 0.0)
	if _charge_dir.length_squared() < 0.01:
		_charge_dir = Vector3(_facing, 0.0, 0.0)
	_charge_dir = _charge_dir.normalized()

	var dur: float = HEAVY_TELEGRAPH_P2 if phase >= 2 else HEAVY_TELEGRAPH_P1
	_enter_state(BossState.HEAVY_TELEGRAPH, dur)
	attack_weight = &"heavy"
	is_telegraphing = true
	is_parryable = true
	_show_prompt("[B+LB] 重钟顶飞母球！", Color(1.0, 0.56, 0.24))


func _process_heavy_telegraph(_delta: float) -> void:
	if not _chalk_puff_done and _state_timer <= _state_duration * 0.55:
		_chalk_puff_done = true
		_spawn_chalk_puff()
	if _state_timer <= 0.0:
		_enter_state(BossState.HEAVY_CHARGE, HEAVY_CHARGE_DUR)
		attack_weight = &"heavy"
		is_telegraphing = true
		is_parryable = true


func _process_heavy_charge(delta: float) -> void:
	_arc_phase += delta * 5.6
	var perp := Vector3(-_charge_dir.y, _charge_dir.x, 0.0)
	var spd: float = HEAVY_CHARGE_SPEED_P2 if phase >= 2 else HEAVY_CHARGE_SPEED_P1
	velocity = _charge_dir * spd + perp * (sin(_arc_phase) * 4.5)
	global_position += velocity * delta
	if _state_timer <= 0.0:
		is_telegraphing = false
		is_parryable = false
		velocity = Vector3.ZERO
		_pick_new_drift_spot()
		_enter_state(BossState.IDLE_DRIFT, 1.50 if phase >= 2 else 1.85)


func _start_re_rack(count: int) -> void:
	re_rack_count += 1
	_enter_state(BossState.RE_RACK, 1.15)
	attack_weight = &"light"
	is_telegraphing = false
	is_parryable = false
	_show_prompt("重摆残局 · %d 颗彩玉！" % count, Color(0.98, 0.88, 0.42))
	re_rack_requested.emit(count)
	boss_feedback.emit("星盘司球翁轻叩玉杆——「重摆残局」！%d 颗彩玉落位！" % count, Color(1.0, 0.88, 0.44))
	if audio_chime != null:
		audio_chime.play_save_bell()


func _process_re_rack(delta: float) -> void:
	global_position = global_position.lerp(_home_pos, minf(1.0, delta * 4.5))
	if _state_timer <= 0.0:
		_pick_new_drift_spot()
		_enter_state(BossState.IDLE_DRIFT, 1.35)


func _process_stunned(delta: float) -> void:
	stun_timer = maxf(0.0, stun_timer - delta)
	velocity = velocity.move_toward(Vector3.ZERO, 24.0 * delta)
	global_position += velocity * delta
	if stun_timer <= 0.0:
		_pick_new_drift_spot()
		_enter_state(BossState.IDLE_DRIFT, 1.15)


func _process_phase_transition(delta: float) -> void:
	global_position = global_position.lerp(_home_pos, minf(1.0, delta * 4.0))
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		if _pending_p2_rerack:
			_pending_p2_rerack = false
			_start_re_rack(P2_RERACK_COUNT)
		else:
			_enter_state(BossState.IDLE_DRIFT, 1.2)


## ── 弹反响应 ──
func on_parried(from_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if is_defeated:
		return
	var away := Vector3(global_position.x - from_pos.x, global_position.y - from_pos.y, 0.0)
	if away.length_squared() < 0.01:
		away = Vector3(-_facing, 0.0, 0.0)
	away = away.normalized()

	if attack_weight == &"heavy" and parry_tier == &"heavy":
		on_heavy_parried(from_pos, away)
		return

	# 轻 LB 成功弹反「直线清台扫杆」：震晕 1.8s，接 X/J 每刀 2 HP！
	apply_stun(SWEEP_PARRY_STUN, away)
	sweep_parried.emit()
	_show_prompt("失衡 1.8s！快接 X/J 2 HP 连斩！", Color(1.0, 0.92, 0.34))
	boss_feedback.emit("叮！轻 LB 完美弹开扫杆！司球翁失衡 1.8s，X/J 连斩 2 HP！", Color(1.0, 0.92, 0.34))


func on_heavy_parried(from_pos: Vector3, aim_dir: Vector3) -> void:
	if is_defeated:
		return
	var launch_dir := Vector3(aim_dir.x, aim_dir.y, 0.0)
	if launch_dir.length_squared() < 0.01:
		launch_dir = Vector3(global_position.x - from_pos.x, global_position.y - from_pos.y, 0.0)
	if launch_dir.length_squared() < 0.01:
		launch_dir = Vector3.RIGHT
	launch_dir = launch_dir.normalized()

	apply_stun(1.25, -launch_dir * 0.5)
	heavy_arc_parried.emit(launch_dir)
	_show_prompt("重钟破招！母球 28 m/s 出膛！", Color(1.0, 0.84, 0.24))
	boss_feedback.emit("当——！B+LB 重钟顶飞重推，银白母球化作高速破阵球！", Color(1.0, 0.86, 0.28))


func apply_stun(duration: float, knock_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	_enter_state(BossState.STUNNED, duration)
	stun_timer = duration
	is_telegraphing = false
	is_parryable = false
	if knock_dir.length_squared() > 0.01:
		velocity = knock_dir.normalized() * 6.0


## ── 统一扣血入口（含 36 HP 硬锁转阶段 + D-68 零自杀）──
func apply_damage_with_phase_lock(amount: int, hit_source: StringName = &"") -> int:
	if is_defeated or amount <= 0:
		return 0
	var old_hp: int = hp
	var target_hp: int = maxi(0, hp - amount)
	var trigger_p2: bool = false
	if phase == 1 and target_hp <= PHASE_2_THRESHOLD:
		target_hp = PHASE_2_THRESHOLD
		trigger_p2 = true

	hp = target_hp
	var dealt: int = old_hp - hp
	last_damage_source = hit_source
	_hurt_flash_timer = 0.22
	hp_changed.emit(hp, max_hp, phase)

	if hp <= 0:
		_trigger_defeat()
	elif trigger_p2:
		_enter_phase_2()

	return dealt


## 兼容 eevo_player.gd 的 5 参数 take_damage（X/J、D-60 反吐、B 铁球、LT 大招）
func take_damage(amount: int, hit_dir: Vector3, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated:
		return false
	if not ignore_cooldown and _hit_cooldown > 0.0:
		return false

	var actual_dmg: int = amount
	var auto_stun_dur: float = 0.0

	if hit_source == &"whip":
		if state == BossState.STUNNED or state == BossState.RE_RACK:
			actual_dmg = 2
		else:
			actual_dmg = 1
	elif hit_source == &"swallow_shot":
		actual_dmg = 4
		auto_stun_dur = 1.0
	elif hit_source == &"iron_ball":
		actual_dmg = 2
	elif hit_source == &"orange_bounce" or hit_source == &"orange_parry_boost":
		actual_dmg = 3
	elif hit_source == &"ultimate_shockwave" or hit_source == &"ultimate_cannon" or hit_source == &"ultimate_meteor":
		actual_dmg = maxi(3, amount)

	var dealt: int = apply_damage_with_phase_lock(actual_dmg, hit_source)
	if dealt <= 0:
		return false

	_hit_cooldown = 0.14
	if auto_stun_dur > 0.0 and not is_defeated and state != BossState.PHASE_TRANSITION:
		apply_stun(auto_stun_dur, hit_dir)
	elif cause_stun and state != BossState.STUNNED and state != BossState.PHASE_TRANSITION and not is_defeated and hit_source != &"whip":
		apply_stun(0.75, hit_dir)

	if audio_chime != null and hit_source == &"whip":
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.12, 0.09)
	return true


func _enter_phase_2() -> void:
	phase = 2
	_pending_p2_rerack = true
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	_enter_state(BossState.PHASE_TRANSITION, 0.90)
	phase_changed.emit(2)
	hp_changed.emit(hp, max_hp, phase)
	boss_feedback.emit("半血转阶段！星盘司球翁扶正单片镜——准备「重摆残局」!", Color(1.0, 0.84, 0.34))
	camera_shake_requested.emit(0.24, 0.22)
	hitstop_requested.emit(0.06)


func _trigger_defeat() -> void:
	hp = 0
	is_defeated = true
	permanently_defeated = true
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	velocity = Vector3.ZERO
	_enter_state(BossState.DEFEATED, 0.0)
	if _defeat_label != null:
		_defeat_label.visible = true
	if _prompt_label != null:
		_prompt_label.visible = false
	if audio_chime != null:
		audio_chime.play_jackpot_chime()
		audio_chime.play_save_bell()
	defeated_signal.emit()
	hp_changed.emit(hp, max_hp, phase)
	boss_feedback.emit("清台谢幕！司球翁横杆致礼——整张失重星盘台永留给你练球。", Color(0.98, 0.96, 0.78))


## R 键秒重打：彻底重置到 72/72 P1（含清除 permanently_defeated！）
func force_retry_reset() -> void:
	hp = MAX_HP
	max_hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	attack_weight = &"light"
	_next_action_idx = 0
	_pending_p2_rerack = false
	_hit_cooldown = 0.0
	_hurt_flash_timer = 0.0
	jade_shots_fired = 0
	sweep_count = 0
	heavy_push_count = 0
	re_rack_count = 0
	last_damage_source = &""
	action_history.clear()
	global_position = _home_pos
	_target_drift_pos = _home_pos
	velocity = Vector3.ZERO
	if _defeat_label != null:
		_defeat_label.visible = false
	_enter_state(BossState.IDLE_DRIFT, 1.45)
	hp_changed.emit(hp, max_hp, phase)


## 逃跑脱战重置（D-32 / D-05）：绝不复活已 permanently_defeated 的 Boss！
func on_escape_reset() -> void:
	if permanently_defeated:
		is_defeated = true
		hp = 0
		_enter_state(BossState.DEFEATED, 0.0)
		return
	force_retry_reset()


func _enter_state(new_state: BossState, duration: float) -> void:
	state = new_state
	_state_duration = maxf(0.01, duration)
	_state_timer = duration
	if new_state != BossState.SWEEP_TELEGRAPH and new_state != BossState.SWEEP_ACTIVE and new_state != BossState.HEAVY_TELEGRAPH and new_state != BossState.HEAVY_CHARGE:
		is_telegraphing = false
		is_parryable = false
	if new_state == BossState.IDLE_DRIFT and _prompt_label != null:
		_prompt_label.visible = false


func _face_player() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		_facing = -1.0 if _player_ref.global_position.x <= global_position.x else 1.0


func _pick_new_drift_spot() -> void:
	var side_x: float = 8.4 if (_next_action_idx % 2 == 0) else -8.4
	if _player_ref != null and is_instance_valid(_player_ref):
		side_x = 8.6 if _player_ref.global_position.x < 0.0 else -8.6
	_target_drift_pos = Vector3(side_x, randf_range(4.2, 9.8), 0.0)


func _clamp_to_table() -> void:
	global_position.x = clampf(global_position.x, FLOAT_MIN_X, FLOAT_MAX_X)
	global_position.y = clampf(global_position.y, FLOAT_MIN_Y, FLOAT_MAX_Y)
	global_position.z = 0.0


func _show_prompt(msg: String, color: Color) -> void:
	if _prompt_label == null:
		return
	_prompt_label.text = msg
	_prompt_label.modulate = color
	_prompt_label.visible = true


## ── 独立老物件纯几何建构：浮空星盘铜老翁 + 单片放大镜 + 羊脂玉杆 ──
func _build_astrolabe_elder_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_visual_root.add_child(_body_pivot)

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = Color(0.86, 0.70, 0.36)
	_brass_mat.metallic = 0.82
	_brass_mat.roughness = 0.28

	_emerald_mat = StandardMaterial3D.new()
	_emerald_mat.albedo_color = Color(0.08, 0.34, 0.26)
	_emerald_mat.roughness = 0.62

	var porcelain_mat := StandardMaterial3D.new()
	porcelain_mat.albedo_color = Color(0.95, 0.96, 0.94)
	porcelain_mat.roughness = 0.24

	var jade_cue_mat := StandardMaterial3D.new()
	jade_cue_mat.albedo_color = Color(0.76, 0.96, 0.86)
	jade_cue_mat.roughness = 0.16
	jade_cue_mat.emission_enabled = true
	jade_cue_mat.emission = Color(0.28, 0.88, 0.72)
	jade_cue_mat.emission_energy_multiplier = 0.45

	# 1. 瓷白测星筒躯干（清瘦修长，与甲虫彻底拉开轮廓！）
	var torso := MeshInstance3D.new()
	var t_mesh := CylinderMesh.new()
	t_mesh.top_radius = 0.34
	t_mesh.bottom_radius = 0.56
	t_mesh.height = 1.65
	t_mesh.radial_segments = 20
	torso.mesh = t_mesh
	torso.position = Vector3(0.0, -0.08, 0.0)
	torso.set_surface_override_material(0, porcelain_mat)
	_body_pivot.add_child(torso)

	# 2. 翡翠绿绒面遮光帽檐 + 黄铜顶冠
	var hat := MeshInstance3D.new()
	var h_mesh := CylinderMesh.new()
	h_mesh.top_radius = 0.22
	h_mesh.bottom_radius = 0.72
	h_mesh.height = 0.34
	h_mesh.radial_segments = 20
	hat.mesh = h_mesh
	hat.position = Vector3(0.0, 0.86, 0.0)
	hat.set_surface_override_material(0, _emerald_mat)
	_body_pivot.add_child(hat)

	var finial := MeshInstance3D.new()
	var f_mesh := SphereMesh.new()
	f_mesh.radius = 0.14
	f_mesh.height = 0.28
	finial.mesh = f_mesh
	finial.position = Vector3(0.0, 1.12, 0.0)
	finial.set_surface_override_material(0, _brass_mat)
	_body_pivot.add_child(finial)

	# 3. 标志性黄铜单片放大镜单眸
	_monocle_pivot = Node3D.new()
	_monocle_pivot.position = Vector3(0.0, 0.36, 0.48)
	_body_pivot.add_child(_monocle_pivot)

	var rim := MeshInstance3D.new()
	var r_mesh := TorusMesh.new()
	r_mesh.inner_radius = 0.20
	r_mesh.outer_radius = 0.26
	r_mesh.rings = 24
	r_mesh.ring_segments = 10
	rim.mesh = r_mesh
	rim.rotation.x = PI * 0.5
	rim.set_surface_override_material(0, _brass_mat)
	_monocle_pivot.add_child(rim)

	var lens := MeshInstance3D.new()
	var l_mesh := SphereMesh.new()
	l_mesh.radius = 0.20
	l_mesh.height = 0.12
	lens.mesh = l_mesh
	_monocle_mat = StandardMaterial3D.new()
	_monocle_mat.albedo_color = Color(0.54, 0.98, 0.88, 0.90)
	_monocle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_monocle_mat.emission_enabled = true
	_monocle_mat.emission = Color(0.42, 0.96, 0.84)
	_monocle_mat.emission_energy_multiplier = 2.0
	lens.set_surface_override_material(0, _monocle_mat)
	_monocle_pivot.add_child(lens)

	# 4. 背后双层反向旋转星盘浑天仪铜环
	_ring_outer = Node3D.new()
	_ring_outer.position = Vector3(0.0, 0.08, -0.22)
	_visual_root.add_child(_ring_outer)
	var ro_mesh := MeshInstance3D.new()
	var ro_t := TorusMesh.new()
	ro_t.inner_radius = 1.06
	ro_t.outer_radius = 1.15
	ro_t.rings = 40
	ro_t.ring_segments = 10
	ro_mesh.mesh = ro_t
	ro_mesh.rotation.x = PI * 0.5
	ro_mesh.set_surface_override_material(0, _brass_mat)
	_ring_outer.add_child(ro_mesh)

	_ring_inner = Node3D.new()
	_ring_inner.position = Vector3(0.0, 0.08, -0.22)
	_visual_root.add_child(_ring_inner)
	var ri_mesh := MeshInstance3D.new()
	var ri_t := TorusMesh.new()
	ri_t.inner_radius = 0.78
	ri_t.outer_radius = 0.85
	ri_t.rings = 32
	ri_t.ring_segments = 8
	ri_mesh.mesh = ri_t
	ri_mesh.rotation = Vector3(PI * 0.5, 0.45, 0.0)
	ri_mesh.set_surface_override_material(0, _brass_mat)
	_ring_inner.add_child(ri_mesh)

	# 5. 左右可伸缩羊脂玉球杆长臂
	_cue_left = _build_cue_arm(-1.0, jade_cue_mat)
	_cue_right = _build_cue_arm(1.0, jade_cue_mat)

	# 6. 招式瞄准激光预警线（扫杆亮金 / 点射青绿 / 重推绯红）
	_aim_sight_mesh = MeshInstance3D.new()
	var s_box := BoxMesh.new()
	s_box.size = Vector3(12.0, 0.08, 0.05)
	_aim_sight_mesh.mesh = s_box
	_aim_sight_mat = StandardMaterial3D.new()
	_aim_sight_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_sight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_sight_mat.albedo_color = Color(1.0, 0.90, 0.34, 0.85)
	_aim_sight_mesh.set_surface_override_material(0, _aim_sight_mat)
	_aim_sight_mesh.visible = false
	_visual_root.add_child(_aim_sight_mesh)

	# 7. 重推猩红预警大光环
	_heavy_ring = MeshInstance3D.new()
	var hr_t := TorusMesh.new()
	hr_t.inner_radius = 1.28
	hr_t.outer_radius = 1.46
	hr_t.rings = 36
	hr_t.ring_segments = 10
	_heavy_ring.mesh = hr_t
	_heavy_ring.rotation.x = PI * 0.5
	var hr_mat := StandardMaterial3D.new()
	hr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hr_mat.albedo_color = Color(1.0, 0.40, 0.18, 0.92)
	_heavy_ring.set_surface_override_material(0, hr_mat)
	_heavy_ring.visible = false
	_visual_root.add_child(_heavy_ring)

	# 8. 极简提示与谢幕字幕
	_prompt_label = Label3D.new()
	_prompt_label.position = Vector3(0.0, 1.85, 0.35)
	_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt_label.no_depth_test = true
	_prompt_label.font_size = 34
	_prompt_label.pixel_size = 0.011
	_prompt_label.outline_size = 7
	_prompt_label.outline_modulate = Color(0.04, 0.06, 0.08, 0.95)
	if _sys_font != null:
		_prompt_label.font = _sys_font
	_prompt_label.visible = false
	add_child(_prompt_label)

	_defeat_label = Label3D.new()
	_defeat_label.position = Vector3(0.0, 1.95, 0.35)
	_defeat_label.text = "✓ 清台 · 横杆致礼"
	_defeat_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_defeat_label.no_depth_test = true
	_defeat_label.font_size = 38
	_defeat_label.pixel_size = 0.012
	_defeat_label.modulate = Color(1.0, 0.95, 0.72)
	_defeat_label.outline_size = 8
	_defeat_label.outline_modulate = Color(0.04, 0.08, 0.08, 0.95)
	if _sys_font != null:
		_defeat_label.font = _sys_font
	_defeat_label.visible = false
	add_child(_defeat_label)


func _build_cue_arm(side: float, cue_mat: StandardMaterial3D) -> Node3D:
	var arm := Node3D.new()
	arm.position = Vector3(side * 0.78, -0.05, 0.12)
	_body_pivot.add_child(arm)

	var shaft := MeshInstance3D.new()
	var s_mesh := CylinderMesh.new()
	s_mesh.top_radius = 0.038
	s_mesh.bottom_radius = 0.072
	s_mesh.height = 2.4
	s_mesh.radial_segments = 12
	shaft.mesh = s_mesh
	shaft.rotation.z = PI * 0.5
	shaft.set_surface_override_material(0, cue_mat)
	arm.add_child(shaft)

	var tip := MeshInstance3D.new()
	var tip_m := SphereMesh.new()
	tip_m.radius = 0.075
	tip_m.height = 0.15
	tip.mesh = tip_m
	tip.position = Vector3(-side * 1.2, 0.0, 0.0)
	var tip_mat := StandardMaterial3D.new()
	tip_mat.albedo_color = Color(0.26, 0.84, 0.98)
	tip_mat.emission_enabled = true
	tip_mat.emission = Color(0.26, 0.88, 1.0)
	tip_mat.emission_energy_multiplier = 1.6
	tip.set_surface_override_material(0, tip_mat)
	arm.add_child(tip)
	return arm


func _update_visuals(delta: float) -> void:
	if _ring_outer != null:
		var spd: float = 0.45 if not is_defeated else 0.14
		if state == BossState.HEAVY_TELEGRAPH or state == BossState.SWEEP_TELEGRAPH:
			spd = 2.8
		elif state == BossState.RE_RACK:
			spd = 3.6
		_ring_outer.rotation.z += spd * delta
	if _ring_inner != null:
		_ring_inner.rotation.z -= (0.72 if not is_defeated else 0.18) * delta
		_ring_inner.rotation.y += 0.36 * delta

	if _monocle_pivot != null and _player_ref != null and is_instance_valid(_player_ref):
		var offset_x: float = clampf((_player_ref.global_position.x - global_position.x) * 0.025, -0.22, 0.22)
		var offset_y: float = clampf((_player_ref.global_position.y - global_position.y) * 0.020, -0.14, 0.14)
		_monocle_pivot.position = Vector3(offset_x, 0.36 + offset_y, 0.48)

	if _body_pivot != null:
		if is_defeated:
			# 温柔谢幕：优雅俯首 18°
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, deg_to_rad(18.0), minf(1.0, delta * 3.0))
		elif state == BossState.STUNNED:
			_body_pivot.rotation.z = sin(_anim_time * 18.0) * 0.24
		else:
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, sin(_anim_time * 1.6) * 0.05, minf(1.0, delta * 6.0))

	if _cue_left != null and _cue_right != null:
		if is_defeated:
			# 谢幕时双杆平放致礼
			_cue_left.rotation.z = lerp_angle(_cue_left.rotation.z, 0.0, minf(1.0, delta * 4.0))
			_cue_right.rotation.z = lerp_angle(_cue_right.rotation.z, 0.0, minf(1.0, delta * 4.0))
			_cue_left.position = _cue_left.position.lerp(Vector3(0.0, -0.65, 0.22), minf(1.0, delta * 4.0))
			_cue_right.position = _cue_right.position.lerp(Vector3(0.0, -0.82, 0.22), minf(1.0, delta * 4.0))
		elif state == BossState.JADE_TELEGRAPH or state == BossState.HEAVY_TELEGRAPH:
			var pull: float = 0.55 if state == BossState.HEAVY_TELEGRAPH else 0.35
			_cue_left.position = _cue_left.position.lerp(Vector3(-0.78 - pull, -0.05, 0.12), minf(1.0, delta * 8.0))
			_cue_right.position = _cue_right.position.lerp(Vector3(0.78 + pull, -0.05, 0.12), minf(1.0, delta * 8.0))
		else:
			_cue_left.position = _cue_left.position.lerp(Vector3(-0.78, -0.05 + sin(_anim_time * 2.0) * 0.06, 0.12), minf(1.0, delta * 6.0))
			_cue_right.position = _cue_right.position.lerp(Vector3(0.78, -0.05 - sin(_anim_time * 2.0) * 0.06, 0.12), minf(1.0, delta * 6.0))

	if _aim_sight_mesh != null:
		var show_sight: bool = state == BossState.SWEEP_TELEGRAPH or state == BossState.HEAVY_TELEGRAPH or state == BossState.JADE_TELEGRAPH
		_aim_sight_mesh.visible = show_sight
		if show_sight:
			var dir: Vector3 = _charge_dir
			if state == BossState.JADE_TELEGRAPH and _player_ref != null and is_instance_valid(_player_ref):
				dir = Vector3(_player_ref.global_position.x - global_position.x, _player_ref.global_position.y - global_position.y, 0.0)
				dir = dir.normalized() if dir.length_squared() > 0.01 else Vector3(_facing, 0.0, 0.0)
			_aim_sight_mesh.rotation = Vector3(0.0, 0.0, atan2(dir.y, dir.x))
			_aim_sight_mesh.position = dir * 6.0 + Vector3(0.0, 0.0, -0.08)
			if state == BossState.HEAVY_TELEGRAPH:
				_aim_sight_mat.albedo_color = Color(1.0, 0.34, 0.18, 0.90)
			elif state == BossState.SWEEP_TELEGRAPH:
				_aim_sight_mat.albedo_color = Color(1.0, 0.92, 0.30, 0.90)
			else:
				_aim_sight_mat.albedo_color = Color(0.32, 0.96, 0.84, 0.72)

	if _heavy_ring != null:
		_heavy_ring.visible = state == BossState.HEAVY_TELEGRAPH or state == BossState.HEAVY_CHARGE
		if _heavy_ring.visible:
			var s: float = 1.0 + 0.16 * sin(_anim_time * 18.0)
			_heavy_ring.scale = Vector3(s, s, 1.0)

	if _monocle_mat != null:
		if _hurt_flash_timer > 0.0:
			_monocle_mat.emission = Color(1.0, 0.96, 0.88)
			_monocle_mat.emission_energy_multiplier = 4.2
		elif state == BossState.HEAVY_TELEGRAPH or state == BossState.HEAVY_CHARGE:
			_monocle_mat.emission = Color(1.0, 0.36, 0.18)
			_monocle_mat.emission_energy_multiplier = 3.6
		elif state == BossState.SWEEP_TELEGRAPH:
			_monocle_mat.emission = Color(1.0, 0.92, 0.28)
			_monocle_mat.emission_energy_multiplier = 3.2
		elif state == BossState.STUNNED:
			_monocle_mat.emission = Color(0.95, 0.82, 0.44)
			_monocle_mat.emission_energy_multiplier = 1.4
		else:
			_monocle_mat.emission = Color(0.42, 0.96, 0.84)
			_monocle_mat.emission_energy_multiplier = 2.0


func _spawn_chalk_puff() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var origin: Vector3 = get_hit_center() + Vector3(_facing * 1.15, 0.25, 0.35)
	for i in range(6):
		var puff := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = randf_range(0.08, 0.14)
		sm.height = sm.radius * 2.0
		puff.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.36, 0.94, 0.98, 0.82)
		puff.set_surface_override_material(0, mat)
		parent_node.add_child(puff)
		puff.global_position = origin
		var scatter := Vector3(randf_range(-0.9, 0.9), randf_range(-0.4, 0.9), randf_range(-0.2, 0.2))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "global_position", origin + scatter, 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.48)
		tw.chain().tween_callback(puff.queue_free)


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
