class_name BossBilliards
extends CharacterBody3D

## 06 / F7 Boss「司镜棱翁」（D-75 去皮重写 · 永久 0.0g 八角星核共振舱 · 镜子飞蛾！）
## 独立老物件剪影：瓷白 × 青铜浑天仪飞蛾 + 双层反向旋转浑天仪金环 + 彩绘玻璃蛾翼 + 琥珀聚光胸镜 + 可碎晶核护罩
##
## 数值与硬锁转阶段（108 HP = 54 + 54）：
## - P1（108 -> 54 HP）：常压 0.0g 光学舱
## - P2（54 -> 0 HP）：开启「有气 12s ↔ 真空 8s」呼吸周期 + 晶核护罩 + 更密集碎星/螺旋
##
## 6 大互斥招式（严格保证 PRISM_BOLT 与 SHARD_FAN / SHARD_SPIRAL 不抢 LB！）：
## 1. SHARD_FAN：3~5 发青白碎星扇弹（can_swallow=false，LB 容错连弹无 0.16s 后摇；直击 1 / 穿晶 4 HP）
## 2. PRISM_BOLT：金琥珀主星核棱弹（can_swallow=true → 触发 1.6s 真时停 D-60 穿晶折射狙击！4/9/14/18 HP + 2.0s 晕）
## 3. SHARD_SPIRAL：缓慢展开的青白螺旋星雨（同样可连弹）
## 4. ANCHOR_HEAVY：D-83 红色激光锁定黑曜重锚核（B+LB 反轰 28 m/s → 10 HP + 碎盾 + 2.2s 大晕！）
## 5. BEAM_SWEEP：10° 聚光扫射幕（整片扇区提前预警 + 慢速扫过 + 最多 5 次反射逐次衰减无害）
## 6. OVERHEAT_REST：散热停机 1.6s（X/J 砍胸镜 2 HP/刀！）

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal shard_volley_requested(origin: Vector3, directions: Array[Vector2], speed: float, tag: StringName)
signal prism_bolt_requested(origin: Vector3, dir: Vector3, speed: float)
signal anchor_heavy_requested(origin: Vector3, dir: Vector3, speed: float)
signal beam_sweep_updated(active: bool, telegraph: bool, origin: Vector2, dir: Vector2)
signal shield_shattered()
signal defeated_signal()
signal boss_feedback(message: String, color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)

enum BossState {
	DORMANT,
	IDLE_HOVER,
	SHARD_FAN_TELEGRAPH,
	SHARD_FAN_FIRE,
	PRISM_BOLT_TELEGRAPH,
	PRISM_BOLT_FIRE,
	SHARD_SPIRAL_ACTIVE,
	ANCHOR_TELEGRAPH,
	ANCHOR_FIRE,
	BEAM_TELEGRAPH,
	BEAM_SWEEP,
	OVERHEAT_REST,
	STUNNED,
	AIR_STAGGERED,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 108
const PHASE_2_THRESHOLD: int = 54

const SHARD_DIRECT_DMG: int = 1
const SHARD_CRYSTAL_DMG: int = 4
const WHIP_NORMAL_DMG: int = 1
const WHIP_REST_DMG: int = 2
const CRYSTAL_SMASH_DMG: int = 6
const HEAVY_ANCHOR_DMG: int = 10
const HEAVY_ANCHOR_STUN: float = 2.2
const PRISM_3PLUS_STUN: float = 2.0
const AIR_GUST_STAGGER: float = 1.1
const OVERHEAT_REST_DURATION: float = 1.6

const BEAM_SWEEP_ARC_DEG: float = 10.0
const BEAM_TELEGRAPH_DUR: float = 1.35
const BEAM_SWEEP_DUR_P1: float = 1.60
const BEAM_SWEEP_DUR_P2: float = 1.35

const FLOAT_ACCEL: float = 6.2
const FLOAT_MAX_SPEED: float = 6.8
const AIR_DRAG_DECEL: float = 1.65
const VACUUM_DRAG_DECEL: float = 0.0
const STUN_AIR_DRAG_DECEL: float = 2.0

const FLOAT_MIN_X: float = -9.6
const FLOAT_MAX_X: float = 9.6
const FLOAT_MIN_Y: float = 2.8
const FLOAT_MAX_Y: float = 13.2
const HIT_HALF_EXTENTS := Vector2(1.25, 1.25)

const MOVE_CYCLE: Array[StringName] = [
	&"PRISM_BOLT",
	&"SHARD_FAN",
	&"BEAM_SWEEP",
	&"OVERHEAT_REST",
	&"PRISM_BOLT",
	&"SHARD_SPIRAL",
	&"ANCHOR_HEAVY",
	&"OVERHEAT_REST",
]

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
var crystal_shield_active: bool = false
var air_gust_flipped: bool = false
var in_vacuum: bool = false

var audio_chime: AudioChime = null
var state: BossState = BossState.IDLE_HOVER
var last_damage_source: StringName = &""
var action_history: Array[StringName] = []
var shard_volleys_fired: int = 0
var prism_bolts_fired: int = 0
var spiral_shots_fired: int = 0
var heavy_anchors_fired: int = 0
var beam_sweeps_performed: int = 0
var beam_sweep_active: bool = false
var beam_sweep_telegraph: bool = false
var beam_current_dir: Vector2 = Vector2.LEFT
var beam_start_angle: float = PI
var beam_end_angle: float = PI
var beam_telegraph_progress: float = 0.0

# 外部注入的互斥查询回调（由主控脚本提供，杜绝 PRISM_BOLT 与 SHARD_FAN 抢 LB）
var _has_active_prism_bolt_cb: Callable = Callable()
var _has_active_shards_cb: Callable = Callable()

var _player_ref: Node3D = null
var _home_pos := Vector3(7.6, 8.0, 0.0)
var _target_hover_pos := Vector3(7.6, 8.0, 0.0)
var _facing: float = -1.0
var _state_timer: float = 0.0
var _state_duration: float = 1.0
var _anim_time: float = 0.0
var _hurt_flash_timer: float = 0.0
var _hit_cooldown: float = 0.0
var _next_action_idx: int = 0
var _spiral_remaining: int = 0
var _spiral_cd: float = 0.0
var _spiral_angle: float = 0.0
var _anchor_dir: Vector3 = Vector3.LEFT
var _pending_p2_shield: bool = false
var _sys_font: SystemFont = null

# 纯几何视觉节点（瓷白 × 青铜浑天仪蛾）
var _visual_root: Node3D = null
var _body_pivot: Node3D = null
var _wing_left: Node3D = null
var _wing_right: Node3D = null
var _ring_outer: Node3D = null
var _ring_inner: Node3D = null
var _lens_mat: StandardMaterial3D = null
var _shield_ring: MeshInstance3D = null
var _laser_sight: MeshInstance3D = null
var _laser_mat: StandardMaterial3D = null
var _prompt_label: Label3D = null
var _defeat_label: Label3D = null


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	axis_lock_linear_z = true
	_sys_font = _create_cjk_font()
	_build_prism_moth_visuals()
	_enter_state(BossState.IDLE_HOVER, 1.15)
	hp_changed.emit(hp, max_hp, phase)


func set_player_ref(p: Node3D) -> void:
	_player_ref = p


func set_in_vacuum(vac: bool) -> void:
	in_vacuum = vac


func set_mutex_callbacks(has_prism_cb: Callable, has_shards_cb: Callable) -> void:
	_has_active_prism_bolt_cb = has_prism_cb
	_has_active_shards_cb = has_shards_cb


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
		BossState.DORMANT: return "星舱静候"
		BossState.IDLE_HOVER: return "棱翼巡游（★ 主打：等金球 [LB] 时停穿晶狙击！）"
		BossState.SHARD_FAN_TELEGRAPH: return "青白碎星扇蓄力！（LB 容错连弹）"
		BossState.SHARD_FAN_FIRE: return "青白碎星扇！（LB 顺滑连弹 *叮叮叮*）"
		BossState.PRISM_BOLT_TELEGRAPH: return "★ 主反击！金琥珀棱弹凝聚！（LB 接球穿晶 4/9/14/18 HP）"
		BossState.PRISM_BOLT_FIRE: return "★ 主反击！金球在空！（按 LB 接住 → 穿晶狙击！）"
		BossState.SHARD_SPIRAL_ACTIVE: return "青白螺旋星雨！（LB 连弹 / 撞晶核清弹）"
		BossState.ANCHOR_TELEGRAPH: return "⚠ 红激光黑曜重锚！（B+LB 反轰10伤 / 喷气脱锁）"
		BossState.ANCHOR_FIRE: return "黑曜重锚飞来！（按住 B+LB 28m/s 轰回！）"
		BossState.BEAM_TELEGRAPH: return "⚠ 10° 聚光扇区预警（快离开闪烁区域！）"
		BossState.BEAM_SWEEP: return "10° 聚光慢速扫射！（RT 锚柱 / 0g 规避）"
		BossState.OVERHEAT_REST: return "散热停机 1.6s！（X/J 砍胸镜 2 HP/刀！）"
		BossState.STUNNED: return "重创失衡！（X/J 砍胸镜 2 HP/刀！）"
		BossState.AIR_STAGGERED: return "气流掀翼硬直 1.1s！（X/J 2 HP/刀！）"
		BossState.PHASE_TRANSITION: return "P2 星核裂变 · 开启周期真空与晶核护罩"
		BossState.DEFEATED: return "星环致礼（八角光学舱已开放）"
	return "司镜棱翁"


func is_vulnerable_for_double_slash() -> bool:
	return state == BossState.OVERHEAT_REST or state == BossState.STUNNED or state == BossState.AIR_STAGGERED


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_update_visuals(delta)

	if is_defeated or state == BossState.DEFEATED or state == BossState.DORMANT:
		velocity = Vector3.ZERO
		if beam_sweep_active or beam_sweep_telegraph:
			_stop_beam_sweep()
		return

	_state_timer = maxf(0.0, _state_timer - delta)

	match state:
		BossState.IDLE_HOVER:
			_process_idle_hover(delta)
		BossState.SHARD_FAN_TELEGRAPH:
			_process_shard_fan_telegraph(delta)
		BossState.SHARD_FAN_FIRE:
			_process_shard_fan_fire(delta)
		BossState.PRISM_BOLT_TELEGRAPH:
			_process_prism_bolt_telegraph(delta)
		BossState.PRISM_BOLT_FIRE:
			_process_prism_bolt_fire(delta)
		BossState.SHARD_SPIRAL_ACTIVE:
			_process_shard_spiral(delta)
		BossState.ANCHOR_TELEGRAPH:
			_process_anchor_telegraph(delta)
		BossState.ANCHOR_FIRE:
			_process_anchor_fire(delta)
		BossState.BEAM_TELEGRAPH:
			_process_beam_telegraph(delta)
		BossState.BEAM_SWEEP:
			_process_beam_sweep(delta)
		BossState.OVERHEAT_REST:
			_process_overheat_rest(delta)
		BossState.STUNNED, BossState.AIR_STAGGERED:
			_process_stunned(delta)
		BossState.PHASE_TRANSITION:
			_process_phase_transition(delta)

	_clamp_to_chamber()


func _apply_zero_g_drift(delta: float, air_drag: float = AIR_DRAG_DECEL) -> void:
	var drag: float = VACUUM_DRAG_DECEL if in_vacuum else air_drag
	if drag > 0.0:
		velocity = velocity.move_toward(Vector3.ZERO, drag * delta)
	global_position += velocity * delta


func _process_idle_hover(delta: float) -> void:
	_face_player()
	var target := _target_hover_pos + Vector3(0.0, sin(_anim_time * 1.4) * 0.65, 0.0)
	var to_target: Vector3 = target - global_position
	to_target.z = 0.0
	var dist: float = to_target.length()
	if dist > 0.45:
		# 失重翼脉推进加速；越接近目标越早收力滑行，产生自然惯性飘停感
		var desired_speed: float = minf(FLOAT_MAX_SPEED, dist * 1.35)
		var desired_vel: Vector3 = (to_target / dist) * desired_speed
		velocity = velocity.move_toward(desired_vel, FLOAT_ACCEL * delta)
	else:
		var drag: float = VACUUM_DRAG_DECEL if in_vacuum else AIR_DRAG_DECEL
		if drag > 0.0:
			velocity = velocity.move_toward(Vector3.ZERO, drag * delta)
	global_position += velocity * delta
	if _state_timer <= 0.0:
		var mv: StringName = pick_next_move()
		execute_move(mv)


## 根据互斥铁律选下一招：棱弹在空禁碎星/螺旋，碎星在空延后棱弹防抢 LB！
func pick_next_move() -> StringName:
	var prism_busy: bool = _has_active_prism_bolt_cb.is_valid() and bool(_has_active_prism_bolt_cb.call())
	var shard_busy: bool = _has_active_shards_cb.is_valid() and bool(_has_active_shards_cb.call())
	for offset in range(MOVE_CYCLE.size()):
		var candidate: StringName = MOVE_CYCLE[(_next_action_idx + offset) % MOVE_CYCLE.size()]
		if prism_busy and (candidate == &"SHARD_FAN" or candidate == &"SHARD_SPIRAL" or candidate == &"PRISM_BOLT"):
			continue
		if shard_busy and candidate == &"PRISM_BOLT":
			continue
		_next_action_idx = (_next_action_idx + offset + 1) % MOVE_CYCLE.size()
		return candidate
	return &"OVERHEAT_REST"


func execute_move(mv: StringName) -> void:
	action_history.append(mv)
	match mv:
		&"SHARD_FAN":
			start_shard_fan()
		&"PRISM_BOLT":
			start_prism_bolt()
		&"SHARD_SPIRAL":
			start_shard_spiral()
		&"ANCHOR_HEAVY":
			start_anchor_heavy()
		&"BEAM_SWEEP":
			start_beam_sweep()
		&"OVERHEAT_REST":
			start_overheat_rest()
		_:
			start_overheat_rest()


func start_shard_fan() -> void:
	# 严格互斥：若主星核棱弹仍在空中，禁止发出碎星扇抢占 LB！
	if _has_active_prism_bolt_cb.is_valid() and bool(_has_active_prism_bolt_cb.call()):
		start_overheat_rest()
		return
	_face_player()
	attack_weight = &"light"
	is_telegraphing = true
	is_parryable = false
	_enter_state(BossState.SHARD_FAN_TELEGRAPH, 0.52 if phase >= 2 else 0.62)
	_show_prompt("青白碎星扇 · LB 连弹!", Color(0.56, 0.96, 1.0))


func _process_shard_fan_telegraph(delta: float) -> void:
	_face_player()
	_apply_zero_g_drift(delta)
	if _state_timer <= 0.0:
		is_telegraphing = false
		_fire_shard_fan_volley()
		_enter_state(BossState.SHARD_FAN_FIRE, 0.45)


func _fire_shard_fan_volley() -> void:
	shard_volleys_fired += 1
	var count: int = 5 if phase >= 2 else 3
	var spread_deg: float = 42.0 if phase >= 2 else 28.0
	var base_dir: Vector2 = _dir_to_player_2d()
	var dirs: Array[Vector2] = []
	for i in range(count):
		var frac: float = 0.0 if count <= 1 else (float(i) / float(count - 1)) * 2.0 - 1.0
		dirs.append(base_dir.rotated(deg_to_rad(frac * spread_deg * 0.5)).normalized())
	var speed: float = 12.8 if phase >= 2 else 11.2
	velocity -= Vector3(base_dir.x, base_dir.y, 0.0) * 1.4
	shard_volley_requested.emit(get_hit_center() + Vector3(base_dir.x * 1.15, base_dir.y * 1.15, 0.0), dirs, speed, &"shard_fan")


func _process_shard_fan_fire(delta: float) -> void:
	_apply_zero_g_drift(delta)
	if _state_timer <= 0.0:
		_pick_new_hover_spot()
		_enter_state(BossState.IDLE_HOVER, 0.95 if phase >= 2 else 1.25)


func start_prism_bolt() -> void:
	if _has_active_shards_cb.is_valid() and bool(_has_active_shards_cb.call()):
		start_beam_sweep()
		return
	_face_player()
	attack_weight = &"light"
	is_telegraphing = true
	is_parryable = false
	_enter_state(BossState.PRISM_BOLT_TELEGRAPH, 0.62 if phase >= 2 else 0.72)
	_show_prompt("★ 主反击！[LB] 接金球 → 穿晶 4/9/14/18 HP!", Color(1.0, 0.86, 0.28))


func _process_prism_bolt_telegraph(delta: float) -> void:
	_face_player()
	_apply_zero_g_drift(delta)
	if _state_timer <= 0.0:
		is_telegraphing = false
		_fire_prism_bolt()
		_enter_state(BossState.PRISM_BOLT_FIRE, 0.80)


func _fire_prism_bolt() -> void:
	prism_bolts_fired += 1
	var dir2: Vector2 = _dir_to_player_2d()
	var origin: Vector3 = get_hit_center() + Vector3(dir2.x * 1.35, dir2.y * 1.35, 0.0)
	var speed: float = 11.0 if phase >= 2 else 9.6
	velocity -= Vector3(dir2.x, dir2.y, 0.0) * 2.4
	prism_bolt_requested.emit(origin, Vector3(dir2.x, dir2.y, 0.0), speed)


func _process_prism_bolt_fire(delta: float) -> void:
	_apply_zero_g_drift(delta)
	# 主星核棱弹在空期间拉长等待，绝不切碎星扇抢键
	if _state_timer <= 0.0:
		_pick_new_hover_spot()
		_enter_state(BossState.IDLE_HOVER, 1.35)


func start_shard_spiral() -> void:
	if _has_active_prism_bolt_cb.is_valid() and bool(_has_active_prism_bolt_cb.call()):
		start_overheat_rest()
		return
	_face_player()
	_spiral_remaining = 8 if phase >= 2 else 6
	_spiral_cd = 0.0
	_spiral_angle = atan2(_dir_to_player_2d().y, _dir_to_player_2d().x) - 0.8
	attack_weight = &"light"
	is_telegraphing = false
	is_parryable = false
	_enter_state(BossState.SHARD_SPIRAL_ACTIVE, float(_spiral_remaining) * 0.24 + 0.35)
	_show_prompt("青白螺旋星雨 · LB 连弹 / B+RB 撞晶清弹", Color(0.56, 0.96, 1.0))


func _process_shard_spiral(delta: float) -> void:
	_apply_zero_g_drift(delta)
	_spiral_cd -= delta
	if _spiral_remaining > 0 and _spiral_cd <= 0.0:
		_spiral_remaining -= 1
		_spiral_cd = 0.21 if phase >= 2 else 0.26
		spiral_shots_fired += 1
		var d := Vector2(cos(_spiral_angle), sin(_spiral_angle))
		_spiral_angle += 0.42
		var dirs: Array[Vector2] = [d]
		var spd: float = 10.6 if phase >= 2 else 9.4
		velocity -= Vector3(d.x, d.y, 0.0) * 0.45
		shard_volley_requested.emit(get_hit_center() + Vector3(d.x * 1.15, d.y * 1.15, 0.0), dirs, spd, &"shard_spiral")
	if _state_timer <= 0.0 and _spiral_remaining <= 0:
		_pick_new_hover_spot()
		_enter_state(BossState.IDLE_HOVER, 0.95)


func start_anchor_heavy() -> void:
	_face_player()
	var dir2: Vector2 = _dir_to_player_2d()
	_anchor_dir = Vector3(dir2.x, dir2.y, 0.0)
	attack_weight = &"heavy"
	is_telegraphing = true
	is_parryable = true
	_enter_state(BossState.ANCHOR_TELEGRAPH, 0.82 if phase >= 2 else 0.95)
	_show_prompt("[B+LB] 轰回黑曜重锚！(10伤+碎盾)", Color(1.0, 0.36, 0.26))


func _process_anchor_telegraph(delta: float) -> void:
	_apply_zero_g_drift(delta)
	# D-83 红激光紧盯玩家慢速位移，直到发射瞬间定格！
	var dir2: Vector2 = _dir_to_player_2d()
	_anchor_dir = Vector3(dir2.x, dir2.y, 0.0)
	if _state_timer <= 0.0:
		heavy_anchors_fired += 1
		is_telegraphing = false
		is_parryable = false
		var origin: Vector3 = get_hit_center() + _anchor_dir * 1.35
		var spd: float = 14.5 if phase >= 2 else 12.8
		velocity -= _anchor_dir * 3.8
		anchor_heavy_requested.emit(origin, _anchor_dir, spd)
		_enter_state(BossState.ANCHOR_FIRE, 0.58)


func _process_anchor_fire(delta: float) -> void:
	_apply_zero_g_drift(delta)
	if _state_timer <= 0.0:
		_pick_new_hover_spot()
		_enter_state(BossState.IDLE_HOVER, 1.05 if phase >= 2 else 1.25)


func start_beam_sweep() -> void:
	_face_player()
	beam_sweeps_performed += 1
	var aim2: Vector2 = _dir_to_player_2d()
	var center_ang: float = atan2(aim2.y, aim2.x)
	var half_arc: float = deg_to_rad(BEAM_SWEEP_ARC_DEG * 0.5)
	var sweep_sign: float = 1.0 if (beam_sweeps_performed % 2 == 1) else -1.0
	beam_start_angle = center_ang - half_arc * sweep_sign
	beam_end_angle = center_ang + half_arc * sweep_sign
	beam_current_dir = Vector2(cos(beam_start_angle), sin(beam_start_angle))
	beam_sweep_telegraph = true
	beam_sweep_active = false
	beam_telegraph_progress = 0.0
	attack_weight = &"light"
	is_telegraphing = true
	is_parryable = false
	_enter_state(BossState.BEAM_TELEGRAPH, BEAM_TELEGRAPH_DUR)
	_show_prompt("⚠ 10° 聚光扇区预警！", Color(1.0, 0.88, 0.34))
	beam_sweep_updated.emit(false, true, Vector2(global_position.x, global_position.y), beam_current_dir)


func _process_beam_telegraph(delta: float) -> void:
	_apply_zero_g_drift(delta)
	beam_telegraph_progress = clampf(1.0 - (_state_timer / maxf(0.01, _state_duration)), 0.0, 1.0)
	beam_sweep_updated.emit(false, true, Vector2(global_position.x, global_position.y), beam_current_dir)
	if _state_timer <= 0.0:
		beam_sweep_telegraph = false
		beam_sweep_active = true
		beam_telegraph_progress = 1.0
		is_telegraphing = false
		var dur: float = BEAM_SWEEP_DUR_P2 if phase >= 2 else BEAM_SWEEP_DUR_P1
		_enter_state(BossState.BEAM_SWEEP, dur)


func _process_beam_sweep(delta: float) -> void:
	_apply_zero_g_drift(delta, AIR_DRAG_DECEL * 1.15)
	var progress: float = clampf(1.0 - (_state_timer / maxf(0.01, _state_duration)), 0.0, 1.0)
	var ang: float = lerpf(beam_start_angle, beam_end_angle, progress)
	beam_current_dir = Vector2(cos(ang), sin(ang)).normalized()
	beam_sweep_updated.emit(true, false, Vector2(global_position.x, global_position.y), beam_current_dir)
	if _state_timer <= 0.0:
		_stop_beam_sweep()
		start_overheat_rest()


func _stop_beam_sweep() -> void:
	beam_sweep_active = false
	beam_sweep_telegraph = false
	beam_telegraph_progress = 0.0
	beam_sweep_updated.emit(false, false, Vector2(global_position.x, global_position.y), beam_current_dir)


func start_overheat_rest() -> void:
	_stop_beam_sweep()
	attack_weight = &"light"
	is_telegraphing = false
	is_parryable = false
	_enter_state(BossState.OVERHEAT_REST, OVERHEAT_REST_DURATION)
	_show_prompt("散热停机 1.6s · X/J 斩胸镜 2 HP!", Color(0.56, 1.0, 0.78))


func _process_overheat_rest(delta: float) -> void:
	_apply_zero_g_drift(delta, STUN_AIR_DRAG_DECEL)
	if _state_timer <= 0.0:
		_pick_new_hover_spot()
		_enter_state(BossState.IDLE_HOVER, 0.85 if phase >= 2 else 1.15)


func _process_stunned(delta: float) -> void:
	stun_timer = maxf(0.0, stun_timer - delta)
	_apply_zero_g_drift(delta, STUN_AIR_DRAG_DECEL)
	if stun_timer <= 0.0:
		air_gust_flipped = false
		_pick_new_hover_spot()
		_enter_state(BossState.IDLE_HOVER, 0.90)


func _process_phase_transition(delta: float) -> void:
	var to_home: Vector3 = _home_pos - global_position
	to_home.z = 0.0
	var dist: float = to_home.length()
	if dist > 0.35:
		var desired_vel: Vector3 = (to_home / dist) * minf(FLOAT_MAX_SPEED * 1.25, dist * 1.8)
		velocity = velocity.move_toward(desired_vel, FLOAT_ACCEL * 1.4 * delta)
	else:
		_apply_zero_g_drift(delta, AIR_DRAG_DECEL)
		if _state_timer <= 0.0:
			if _pending_p2_shield:
				_pending_p2_shield = false
				crystal_shield_active = true
			_enter_state(BossState.IDLE_HOVER, 0.90)
		return
	global_position += velocity * delta
	if _state_timer <= 0.0:
		if _pending_p2_shield:
			_pending_p2_shield = false
			crystal_shield_active = true
		_enter_state(BossState.IDLE_HOVER, 0.90)


## 手动复压手轮阀骤然涌入的气流掀翻蛾翼，强制 1.1s 硬直！
func apply_air_gust_stagger(duration: float = AIR_GUST_STAGGER, push_dir: Vector2 = Vector2.RIGHT) -> void:
	if is_defeated:
		return
	_stop_beam_sweep()
	air_gust_flipped = true
	_enter_state(BossState.AIR_STAGGERED, duration)
	stun_timer = duration
	is_telegraphing = false
	is_parryable = false
	velocity = Vector3(push_dir.x * 5.2, push_dir.y * 2.5, 0.0)
	_show_prompt("气流掀翼硬直 %.1fs! X/J 2 HP!" % duration, Color(0.46, 0.98, 0.94))
	boss_feedback.emit("嘶——！复压气流掀翻司镜棱翁浮翼，硬直 %.1fs！" % duration, Color(0.48, 0.98, 0.94))
	camera_shake_requested.emit(0.18, 0.14)


func shatter_crystal_shield() -> void:
	if not crystal_shield_active:
		return
	crystal_shield_active = false
	shield_shattered.emit()
	boss_feedback.emit("咔嚓！晶核护罩粉碎！", Color(1.0, 0.88, 0.34))


func on_parried(from_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if is_defeated:
		return
	if attack_weight == &"heavy" and parry_tier == &"heavy":
		on_heavy_parried(from_pos, (global_position - from_pos).normalized())
		return
	var away := (global_position - from_pos)
	away.z = 0.0
	apply_stun(1.2, away.normalized() if away.length_squared() > 0.01 else Vector3.RIGHT)


func on_heavy_parried(from_pos: Vector3, _aim_dir: Vector3) -> void:
	if is_defeated:
		return
	var away := global_position - from_pos
	away.z = 0.0
	if state == BossState.ANCHOR_TELEGRAPH:
		_stop_beam_sweep()
		var dealt: int = apply_damage_with_phase_lock(HEAVY_ANCHOR_DMG, &"heavy_anchor_return")
		shatter_crystal_shield()
		if not is_defeated and state != BossState.PHASE_TRANSITION:
			apply_stun(HEAVY_ANCHOR_STUN, away.normalized() if away.length_squared() > 0.01 else Vector3.RIGHT)
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()
		hitstop_requested.emit(0.07)
		camera_shake_requested.emit(0.32, 0.22)
		boss_feedback.emit("当——！B+LB 重锚反轰胸口！-%d HP + 碎盾 + 2.2s 大晕！" % dealt, Color(1.0, 0.84, 0.24))


func apply_stun(duration: float, knock_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	_stop_beam_sweep()
	_enter_state(BossState.STUNNED, duration)
	stun_timer = duration
	is_telegraphing = false
	is_parryable = false
	if knock_dir.length_squared() > 0.01:
		velocity = knock_dir.normalized() * 4.5


## 统一扣血入口（54 HP 硬锁转阶段 + P2 触发 12s/8s 真空循环与晶核护罩）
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
	_hurt_flash_timer = 0.24
	hp_changed.emit(hp, max_hp, phase)

	if hp <= 0:
		_trigger_defeat()
	elif trigger_p2:
		_enter_phase_2()

	return dealt


## 兼容 eevo_player.gd 的 5 参数 take_damage（X/J 平时 1 / 停机·硬直·眩晕 2 HP）
func take_damage(amount: int, hit_dir: Vector3, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated:
		return false
	if not ignore_cooldown and _hit_cooldown > 0.0:
		return false

	var actual_dmg: int = amount
	var auto_stun_dur: float = 0.0

	if hit_source == &"whip":
		actual_dmg = WHIP_REST_DMG if is_vulnerable_for_double_slash() else WHIP_NORMAL_DMG
	elif hit_source == &"swallow_shot":
		actual_dmg = 4
		auto_stun_dur = 1.0
	elif hit_source == &"iron_ball":
		actual_dmg = 2
	elif hit_source == &"ultimate_shockwave" or hit_source == &"ultimate_cannon" or hit_source == &"ultimate_meteor":
		actual_dmg = maxi(3, amount)

	var dealt: int = apply_damage_with_phase_lock(actual_dmg, hit_source)
	if dealt <= 0:
		return false

	_hit_cooldown = 0.14
	if auto_stun_dur > 0.0 and not is_defeated and state != BossState.PHASE_TRANSITION:
		apply_stun(auto_stun_dur, hit_dir)
	elif cause_stun and not is_defeated and state != BossState.PHASE_TRANSITION and hit_source != &"whip":
		apply_stun(0.75, hit_dir)

	if audio_chime != null and hit_source == &"whip":
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.11, 0.08)
	return true


func _enter_phase_2() -> void:
	phase = 2
	_pending_p2_shield = true
	_stop_beam_sweep()
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	_enter_state(BossState.PHASE_TRANSITION, 0.85)
	phase_changed.emit(2)
	hp_changed.emit(hp, max_hp, phase)
	boss_feedback.emit("半血转阶段！P2 开启「有气 12s ↔ 真空 8s」周期与晶核护罩！", Color(1.0, 0.84, 0.34))
	camera_shake_requested.emit(0.24, 0.22)
	hitstop_requested.emit(0.06)


func _trigger_defeat() -> void:
	hp = 0
	is_defeated = true
	permanently_defeated = true
	crystal_shield_active = false
	air_gust_flipped = false
	_stop_beam_sweep()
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
	boss_feedback.emit("星环致礼！司镜棱翁收翼俯首——八角星核共振舱永留给你赏镜。", Color(0.98, 0.96, 0.78))


func force_retry_reset() -> void:
	hp = MAX_HP
	max_hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	crystal_shield_active = false
	air_gust_flipped = false
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	attack_weight = &"light"
	_next_action_idx = 0
	_pending_p2_shield = false
	_hit_cooldown = 0.0
	_hurt_flash_timer = 0.0
	shard_volleys_fired = 0
	prism_bolts_fired = 0
	spiral_shots_fired = 0
	heavy_anchors_fired = 0
	beam_sweeps_performed = 0
	last_damage_source = &""
	action_history.clear()
	in_vacuum = false
	_stop_beam_sweep()
	global_position = _home_pos
	_target_hover_pos = _home_pos
	velocity = Vector3.ZERO
	if _defeat_label != null:
		_defeat_label.visible = false
	_enter_state(BossState.IDLE_HOVER, 1.15)
	hp_changed.emit(hp, max_hp, phase)


func on_escape_reset() -> void:
	if permanently_defeated:
		is_defeated = true
		hp = 0
		_stop_beam_sweep()
		_enter_state(BossState.DEFEATED, 0.0)
		return
	force_retry_reset()


func _enter_state(new_state: BossState, duration: float) -> void:
	state = new_state
	_state_duration = maxf(0.01, duration)
	_state_timer = duration
	if new_state != BossState.ANCHOR_TELEGRAPH:
		is_parryable = false
	if new_state != BossState.SHARD_FAN_TELEGRAPH and new_state != BossState.PRISM_BOLT_TELEGRAPH and new_state != BossState.ANCHOR_TELEGRAPH and new_state != BossState.BEAM_TELEGRAPH:
		is_telegraphing = false
	if new_state == BossState.IDLE_HOVER and _prompt_label != null:
		_prompt_label.visible = false


func _dir_to_player_2d() -> Vector2:
	if _player_ref != null and is_instance_valid(_player_ref):
		var d := Vector2(_player_ref.global_position.x - global_position.x, _player_ref.global_position.y - global_position.y)
		if d.length_squared() > 0.001:
			return d.normalized()
	return Vector2(_facing, 0.0)


func _face_player() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		_facing = -1.0 if _player_ref.global_position.x <= global_position.x else 1.0


func _pick_new_hover_spot() -> void:
	var side_x: float = 7.6 if (_next_action_idx % 2 == 0) else -7.6
	if _player_ref != null and is_instance_valid(_player_ref):
		side_x = 7.8 if _player_ref.global_position.x < 0.0 else -7.8
	_target_hover_pos = Vector3(side_x, randf_range(4.8, 11.4), 0.0)


func _clamp_to_chamber() -> void:
	if global_position.x < FLOAT_MIN_X:
		global_position.x = FLOAT_MIN_X
		velocity.x = absf(velocity.x) * 0.45
	elif global_position.x > FLOAT_MAX_X:
		global_position.x = FLOAT_MAX_X
		velocity.x = -absf(velocity.x) * 0.45
	if global_position.y < FLOAT_MIN_Y:
		global_position.y = FLOAT_MIN_Y
		velocity.y = absf(velocity.y) * 0.45
	elif global_position.y > FLOAT_MAX_Y:
		global_position.y = FLOAT_MAX_Y
		velocity.y = -absf(velocity.y) * 0.45
	global_position.z = 0.0


func _show_prompt(msg: String, color: Color) -> void:
	if _prompt_label == null:
		return
	_prompt_label.text = msg
	_prompt_label.modulate = color
	_prompt_label.visible = true


## ── 纯几何建构：瓷白 × 青铜浑天仪蛾 + 彩绘玻璃翼 + 琥珀胸镜 ──
func _build_prism_moth_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_visual_root.add_child(_body_pivot)

	var porcelain_mat := StandardMaterial3D.new()
	porcelain_mat.albedo_color = Color(0.95, 0.96, 0.98)
	porcelain_mat.roughness = 0.24

	var bronze_mat := StandardMaterial3D.new()
	bronze_mat.albedo_color = Color(0.76, 0.56, 0.28)
	bronze_mat.metallic = 0.84
	bronze_mat.roughness = 0.28

	var glass_teal_mat := StandardMaterial3D.new()
	glass_teal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_teal_mat.albedo_color = Color(0.24, 0.84, 0.90, 0.72)
	glass_teal_mat.roughness = 0.14
	glass_teal_mat.emission_enabled = true
	glass_teal_mat.emission = Color(0.18, 0.68, 0.78)
	glass_teal_mat.emission_energy_multiplier = 0.85

	var glass_amber_mat := StandardMaterial3D.new()
	glass_amber_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_amber_mat.albedo_color = Color(0.98, 0.74, 0.28, 0.72)
	glass_amber_mat.roughness = 0.14
	glass_amber_mat.emission_enabled = true
	glass_amber_mat.emission = Color(0.95, 0.64, 0.18)
	glass_amber_mat.emission_energy_multiplier = 0.80

	# 1. 瓷白蛾身纺锤躯干
	var thorax := MeshInstance3D.new()
	var t_mesh := CapsuleMesh.new()
	t_mesh.radius = 0.44
	t_mesh.height = 1.65
	thorax.mesh = t_mesh
	thorax.set_surface_override_material(0, porcelain_mat)
	_body_pivot.add_child(thorax)

	# 青铜领饰与双羽触须
	var collar := MeshInstance3D.new()
	var c_mesh := TorusMesh.new()
	c_mesh.inner_radius = 0.34
	c_mesh.outer_radius = 0.48
	collar.mesh = c_mesh
	collar.position = Vector3(0.0, 0.56, 0.0)
	collar.rotation.x = PI * 0.5
	collar.set_surface_override_material(0, bronze_mat)
	_body_pivot.add_child(collar)

	for side in [-1.0, 1.0]:
		var ant := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(0.08, 0.86, 0.06)
		ant.mesh = am
		ant.position = Vector3(side * 0.34, 1.15, 0.10)
		ant.rotation.z = -side * 0.44
		ant.set_surface_override_material(0, bronze_mat)
		_body_pivot.add_child(ant)

	# 2. 琥珀聚光胸镜（核心情绪/预警灯）
	_lens_mat = StandardMaterial3D.new()
	_lens_mat.albedo_color = Color(1.0, 0.80, 0.28)
	_lens_mat.emission_enabled = true
	_lens_mat.emission = Color(1.0, 0.72, 0.18)
	_lens_mat.emission_energy_multiplier = 2.4

	var lens_rim := MeshInstance3D.new()
	var lr_t := TorusMesh.new()
	lr_t.inner_radius = 0.26
	lr_t.outer_radius = 0.36
	lens_rim.mesh = lr_t
	lens_rim.position = Vector3(0.0, 0.10, 0.42)
	lens_rim.rotation.x = PI * 0.5
	lens_rim.set_surface_override_material(0, bronze_mat)
	_body_pivot.add_child(lens_rim)

	var lens := MeshInstance3D.new()
	var ls_m := SphereMesh.new()
	ls_m.radius = 0.26
	ls_m.height = 0.20
	lens.mesh = ls_m
	lens.position = Vector3(0.0, 0.10, 0.44)
	lens.set_surface_override_material(0, _lens_mat)
	_body_pivot.add_child(lens)

	# 3. 左右彩绘玻璃蛾翼（青铜翼框 + 透光棱片）
	_wing_left = _build_stained_wing(-1.0, bronze_mat, glass_teal_mat, glass_amber_mat)
	_wing_right = _build_stained_wing(1.0, bronze_mat, glass_teal_mat, glass_amber_mat)

	# 4. 双层反向旋转青铜浑天仪环
	_ring_outer = Node3D.new()
	_ring_outer.position = Vector3(0.0, 0.05, -0.26)
	_visual_root.add_child(_ring_outer)
	var ro_mesh := MeshInstance3D.new()
	var ro_t := TorusMesh.new()
	ro_t.inner_radius = 1.24
	ro_t.outer_radius = 1.34
	ro_t.rings = 40
	ro_t.ring_segments = 10
	ro_mesh.mesh = ro_t
	ro_mesh.rotation.x = PI * 0.5
	ro_mesh.set_surface_override_material(0, bronze_mat)
	_ring_outer.add_child(ro_mesh)

	_ring_inner = Node3D.new()
	_ring_inner.position = Vector3(0.0, 0.05, -0.26)
	_visual_root.add_child(_ring_inner)
	var ri_mesh := MeshInstance3D.new()
	var ri_t := TorusMesh.new()
	ri_t.inner_radius = 0.90
	ri_t.outer_radius = 0.98
	ri_t.rings = 32
	ri_t.ring_segments = 8
	ri_mesh.mesh = ri_t
	ri_mesh.rotation = Vector3(PI * 0.5, 0.5, 0.0)
	ri_mesh.set_surface_override_material(0, bronze_mat)
	_ring_inner.add_child(ri_mesh)

	# 5. P2 晶核护罩光环（被 B+LB 黑曜重锚击碎！）
	_shield_ring = MeshInstance3D.new()
	var sh_t := TorusMesh.new()
	sh_t.inner_radius = 1.50
	sh_t.outer_radius = 1.66
	sh_t.rings = 24
	sh_t.ring_segments = 6
	_shield_ring.mesh = sh_t
	_shield_ring.rotation.x = PI * 0.5
	var sh_mat := StandardMaterial3D.new()
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh_mat.albedo_color = Color(0.62, 0.94, 1.0, 0.78)
	_shield_ring.set_surface_override_material(0, sh_mat)
	_shield_ring.visible = false
	_visual_root.add_child(_shield_ring)

	# 6. D-83 红色激光锁定线（仅 ANCHOR_TELEGRAPH 亮起！）
	_laser_sight = MeshInstance3D.new()
	var l_box := BoxMesh.new()
	l_box.size = Vector3(26.0, 0.09, 0.05)
	_laser_sight.mesh = l_box
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.albedo_color = Color(1.0, 0.16, 0.14, 0.94)
	_laser_sight.set_surface_override_material(0, _laser_mat)
	_laser_sight.visible = false
	_visual_root.add_child(_laser_sight)

	# 7. 极简提示与星环致礼字幕
	_prompt_label = Label3D.new()
	_prompt_label.position = Vector3(0.0, 2.05, 0.45)
	_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt_label.no_depth_test = true
	_prompt_label.font_size = 34
	_prompt_label.pixel_size = 0.011
	_prompt_label.outline_size = 7
	_prompt_label.outline_modulate = Color(0.04, 0.05, 0.10, 0.95)
	if _sys_font != null:
		_prompt_label.font = _sys_font
	_prompt_label.visible = false
	add_child(_prompt_label)

	_defeat_label = Label3D.new()
	_defeat_label.position = Vector3(0.0, 2.15, 0.45)
	_defeat_label.text = "✓ 星环致礼 · 收翼俯首"
	_defeat_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_defeat_label.no_depth_test = true
	_defeat_label.font_size = 38
	_defeat_label.pixel_size = 0.012
	_defeat_label.modulate = Color(1.0, 0.95, 0.72)
	_defeat_label.outline_size = 8
	_defeat_label.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	if _sys_font != null:
		_defeat_label.font = _sys_font
	_defeat_label.visible = false
	add_child(_defeat_label)


func _build_stained_wing(side: float, bronze_mat: StandardMaterial3D, glass_teal: StandardMaterial3D, glass_amber: StandardMaterial3D) -> Node3D:
	var wing := Node3D.new()
	wing.position = Vector3(side * 0.46, 0.12, -0.06)
	_body_pivot.add_child(wing)

	# 上主翼彩绘玻璃 + 铜框
	var upper_pane := MeshInstance3D.new()
	var up_box := BoxMesh.new()
	up_box.size = Vector3(1.85, 0.92, 0.08)
	upper_pane.mesh = up_box
	upper_pane.position = Vector3(side * 0.96, 0.42, 0.0)
	upper_pane.rotation.z = side * 0.28
	upper_pane.set_surface_override_material(0, glass_teal)
	wing.add_child(upper_pane)

	var upper_spar := MeshInstance3D.new()
	var sp_box := BoxMesh.new()
	sp_box.size = Vector3(2.02, 0.09, 0.12)
	upper_spar.mesh = sp_box
	upper_spar.position = Vector3(side * 0.98, 0.86, 0.02)
	upper_spar.rotation.z = side * 0.28
	upper_spar.set_surface_override_material(0, bronze_mat)
	wing.add_child(upper_spar)

	# 下副翼琥珀玻璃
	var lower_pane := MeshInstance3D.new()
	var lp_box := BoxMesh.new()
	lp_box.size = Vector3(1.18, 0.72, 0.07)
	lower_pane.mesh = lp_box
	lower_pane.position = Vector3(side * 0.62, -0.44, -0.04)
	lower_pane.rotation.z = -side * 0.34
	lower_pane.set_surface_override_material(0, glass_amber)
	wing.add_child(lower_pane)

	return wing


func _update_visuals(delta: float) -> void:
	if _ring_outer != null:
		var spd: float = 0.50 if not is_defeated else 0.12
		if state == BossState.BEAM_SWEEP or state == BossState.PRISM_BOLT_TELEGRAPH:
			spd = 2.6
		elif state == BossState.STUNNED or state == BossState.AIR_STAGGERED:
			spd = -5.2
		elif state == BossState.OVERHEAT_REST:
			spd = 0.14
		elif state == BossState.ANCHOR_TELEGRAPH:
			spd = 3.4
		_ring_outer.rotation.z += spd * delta
	if _ring_inner != null:
		var inner_spd: float = 0.76 if not is_defeated else 0.16
		if state == BossState.STUNNED or state == BossState.AIR_STAGGERED:
			inner_spd = 4.6
		elif state == BossState.OVERHEAT_REST:
			inner_spd = 0.10
		_ring_inner.rotation.z -= inner_spd * delta
		_ring_inner.rotation.y += (1.8 if (state == BossState.STUNNED or state == BossState.AIR_STAGGERED) else 0.40) * delta

	if _shield_ring != null:
		_shield_ring.visible = crystal_shield_active and not is_defeated
		if _shield_ring.visible:
			_shield_ring.rotation.z += 1.4 * delta
			var s: float = 1.0 + 0.06 * sin(_anim_time * 7.0)
			_shield_ring.scale = Vector3(s, s, 1.0)

	if _wing_left != null and _wing_right != null:
		var flap: float = sin(_anim_time * 3.6) * 0.16
		if is_defeated:
			_wing_left.rotation.y = lerp_angle(_wing_left.rotation.y, 0.78, minf(1.0, delta * 3.0))
			_wing_right.rotation.y = lerp_angle(_wing_right.rotation.y, -0.78, minf(1.0, delta * 3.0))
			_wing_left.rotation.x = lerp_angle(_wing_left.rotation.x, 0.2, minf(1.0, delta * 3.0))
			_wing_right.rotation.x = lerp_angle(_wing_right.rotation.x, 0.2, minf(1.0, delta * 3.0))
		elif state == BossState.AIR_STAGGERED or air_gust_flipped:
			# 气流猛掀浮翼，直观表达 1.1s 破绽！
			_wing_left.rotation.x = lerp_angle(_wing_left.rotation.x, 2.35, minf(1.0, delta * 14.0))
			_wing_right.rotation.x = lerp_angle(_wing_right.rotation.x, -2.35, minf(1.0, delta * 14.0))
			_wing_left.rotation.y = lerp_angle(_wing_left.rotation.y, -0.42, minf(1.0, delta * 12.0))
			_wing_right.rotation.y = lerp_angle(_wing_right.rotation.y, 0.42, minf(1.0, delta * 12.0))
		else:
			_wing_left.rotation.x = lerp_angle(_wing_left.rotation.x, 0.0, minf(1.0, delta * 6.0))
			_wing_right.rotation.x = lerp_angle(_wing_right.rotation.x, 0.0, minf(1.0, delta * 6.0))
			var amp: float = 0.26 if state == BossState.BEAM_SWEEP else 0.14
			_wing_left.rotation.y = flap * (amp / 0.16)
			_wing_right.rotation.y = -flap * (amp / 0.16)

	if _body_pivot != null:
		if is_defeated:
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, deg_to_rad(18.0), minf(1.0, delta * 3.0))
		elif state == BossState.STUNNED or state == BossState.AIR_STAGGERED:
			_body_pivot.rotation.z = sin(_anim_time * 20.0) * 0.30
		elif state == BossState.OVERHEAT_REST:
			# 散热停机时明显低头喘息微抖，一眼读出「可贴脸砍胸镜 2 HP！」
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, -0.22 + sin(_anim_time * 9.0) * 0.04, minf(1.0, delta * 5.0))
		else:
			# 失重漂浮时随水平速度微微侧倾，直观呈现惯性与加速感
			var bank: float = clampf(-velocity.x * 0.045, -0.30, 0.30) + sin(_anim_time * 1.4) * 0.04
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, bank, minf(1.0, delta * 5.0))

	if _laser_sight != null:
		var show_laser: bool = state == BossState.ANCHOR_TELEGRAPH and not is_defeated
		_laser_sight.visible = show_laser
		if show_laser:
			_laser_sight.rotation = Vector3(0.0, 0.0, atan2(_anchor_dir.y, _anchor_dir.x))
			_laser_sight.position = _anchor_dir * 13.0 + Vector3(0.0, 0.0, -0.05)

	if _lens_mat != null:
		if _hurt_flash_timer > 0.0:
			_lens_mat.emission = Color(1.0, 0.98, 0.92)
			_lens_mat.emission_energy_multiplier = 4.6
		elif state == BossState.ANCHOR_TELEGRAPH or state == BossState.ANCHOR_FIRE:
			_lens_mat.emission = Color(1.0, 0.18, 0.16)
			_lens_mat.emission_energy_multiplier = 4.0
		elif state == BossState.SHARD_FAN_TELEGRAPH or state == BossState.SHARD_SPIRAL_ACTIVE:
			_lens_mat.emission = Color(0.42, 0.96, 1.0)
			_lens_mat.emission_energy_multiplier = 3.2
		elif state == BossState.BEAM_TELEGRAPH or state == BossState.BEAM_SWEEP:
			_lens_mat.emission = Color(1.0, 0.92, 0.34)
			_lens_mat.emission_energy_multiplier = 3.8
		elif state == BossState.STUNNED or state == BossState.AIR_STAGGERED:
			var s_pulse: float = 0.5 + 0.5 * sin(_anim_time * 18.0)
			_lens_mat.emission = Color(1.0, 0.96, 0.68).lerp(Color(0.56, 1.0, 0.78), s_pulse)
			_lens_mat.emission_energy_multiplier = lerpf(2.8, 4.4, s_pulse)
		elif is_vulnerable_for_double_slash():
			_lens_mat.emission = Color(0.48, 1.0, 0.72)
			_lens_mat.emission_energy_multiplier = 2.6 + 0.5 * sin(_anim_time * 10.0)
		else:
			_lens_mat.emission = Color(1.0, 0.74, 0.22)
			_lens_mat.emission_energy_multiplier = 2.4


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
