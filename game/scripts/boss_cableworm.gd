class_name BossCableworm
extends CharacterBody3D

## A6 / 10 · 电线虫 Boss「超导检修缆蜈」（96 HP = 48 + 48）
## 独立工业人设（严禁继承 TestEnemy）：
## - 扁宽工业黄铜鳄鱼焊钳车头（双平行夹钳 + 探照灯 + 琥珀单眸，胜利转温润翡翠绿）
## - 无足哑黑波纹方块绝缘护套（7 → 15 节平滑轨迹跟随，**全程碰撞 0 伤害，随便踩背 pogo！**）
## - 每隔 2–3 节显眼的大间距发光琥珀白瓷熔断扣 [▓]（P2 同时点亮 2 枚）
## - 工业两脚高压尾插（碰撞有伤，甩射可吞 D-60 电丸）
##
## 四招循环：
## 1) HUNT_CORE：游猎抢吃场地浮游 ◆ 电容芯成长体节（7 → 15）
## 2) COIL_ARC：大 U 弯盘身围逼，主动把琥珀扣折露在可自咬角度
## 3) WELDER_LUNGE：红激光直线焊钳重扑（0.75s 前摇，B+LB 主菜！）
##    - 擦过甲板双铜锚柱时短暂打滑迸火花
##    - B+LB 迎头弹反进入 0.95s 真时停（Engine.time_scale = 0.0）+ ±120° 金色瞄准弧！
##    - 精准偏头自咬腰间琥珀扣：连环爆 3–5 节（12–16 HP + 爆槽 + 物理缩短虫身！）
##    - 偏撞墙壁：保底 6 HP 撞壁伤 + 短暂震晕
## 4) TAIL_SPIT：尾插甩出可吞电丸（can_swallow = true，D-60 狙核心或熔断扣 4–5 HP）
##
## P2（48 HP 硬锁单虫过热，绝不分裂双虫！）：全舱切 0.0g 增压、同时点亮 2 枚琥珀扣、
## 断节时通知总控掉落临时 7s 电桩（上限 3 根，0.6s 虚影预警，距主角 >= 3.5m）。

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal segment_count_changed(count: int)
signal core_eaten(core_node: Node3D)
signal segments_blasted(world_positions: Array[Vector3], count: int)
signal projectile_spawned(proj: EnemyProjectile)
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal spark_burst_requested(pos: Vector3, count: int, color: Color)
signal overload_requested
signal defeated_signal

enum WormState {
	DORMANT,
	HUNT_CORE,
	COIL_ARC,
	LUNGE_WINDUP,
	LUNGE_DASH,
	TAIL_SPIT,
	SKIDDING,
	STUNNED,
	REDIRECT_FREEZE,
	REDIRECT_FLIGHT,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 96
const PHASE_2_THRESHOLD: int = 48

const ARENA_MIN_X: float = -13.8
const ARENA_MAX_X: float = 13.8
const ARENA_MIN_Y: float = 1.4
const ARENA_MAX_Y: float = 22.6

const START_SEGMENTS: int = 7
const MIN_SEGMENTS: int = 4
const MAX_SEGMENTS: int = 15
const SEG_SPACING: float = 1.68
const TRAIL_STEP: float = 0.14
const MAX_TRAIL_POINTS: int = 340

const HEAD_HALF_EXTENTS := Vector2(1.18, 0.94)
const SEG_HALF_EXTENTS := Vector2(0.84, 0.84)
const FUSE_HALF_EXTENTS := Vector2(0.98, 0.98)
const TAIL_HIT_RADIUS: float = 1.05
const CORE_EAT_RADIUS: float = 1.65
const PILLAR_SKID_RADIUS: float = 1.75
const SELF_BITE_RADIUS: float = 1.65

const SPEED_HUNT_P1: float = 7.8
const SPEED_HUNT_P2: float = 9.6
const SPEED_COIL_P1: float = 8.4
const SPEED_COIL_P2: float = 10.2
const LUNGE_WINDUP_P1: float = 0.75
const LUNGE_WINDUP_P2: float = 0.68
const LUNGE_SPEED_P1: float = 26.0
const LUNGE_SPEED_P2: float = 30.0
const REDIRECT_FREEZE_DURATION: float = 0.95
const REDIRECT_MIN_AIM_TIME: float = 0.14
const REDIRECT_MAX_ANGLE_DEG: float = 120.0
const REDIRECT_MAX_ANGLE_RAD: float = deg_to_rad(REDIRECT_MAX_ANGLE_DEG)
const REDIRECT_FLIGHT_SPEED: float = 35.0
const REDIRECT_FLIGHT_MAX_TIME: float = 1.15
const LUNGE_DURATION: float = 0.72
const PILLAR_SKID_STUN: float = 0.88
const CORE_INTERCEPT_RADIUS: float = 7.5
const CORE_INTERCEPT_STUN: float = 0.55
const SWALLOW_LIT_FUSE_STUN: float = 0.42
const PLAYER_AVOID_RADIUS: float = 2.6
const TAIL_SPIT_CHARGE_TIME: float = 0.28
const WALL_FALLBACK_DAMAGE: int = 6
const WALL_FALLBACK_STUN: float = 1.15

const WHIP_SHELL_DMG: int = 1
const WHIP_FUSE_DMG: int = 2
const SWALLOW_FUSE_DMG: int = 4
const SWALLOW_CRACKED_FUSE_DMG: int = 5
const JET_UNCRACKED_FUSE_DMG: int = 3
const JET_CRACKED_FUSE_DMG: int = 6

const MOVE_CYCLE: Array[StringName] = [
	&"HUNT_CORE",
	&"COIL_ARC",
	&"TAIL_SPIT",
	&"WELDER_LUNGE",
]


## 轻量化段体代理（供 eevo_player.gd 的 X/J 鞭击、pogo 弹跳与吞弹软瞄准使用）
## 关键公平铁律：stun_timer 常驻 999.0，绝不会触发玩家碰撞受伤、误弹反或误扣防御蓝！
class CableSegmentProxy:
	extends Node3D

	var worm: BossCableworm = null
	var seg_index: int = -1
	var is_fuse: bool = false
	var stun_timer: float = 999.0
	var is_defeated: bool = false

	func get_hit_center() -> Vector3:
		return global_position

	func get_hit_half_extents() -> Vector2:
		return FUSE_HALF_EXTENTS if is_fuse else SEG_HALF_EXTENTS

	func allows_safe_bounce() -> bool:
		return true

	func get_attack_weight() -> StringName:
		return &"light"

	func take_damage(amount: int, hit_dir: Vector3 = Vector3.ZERO, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
		if worm == null or not is_instance_valid(worm):
			return false
		return worm.handle_segment_hit(seg_index, amount, hit_dir, cause_stun, ignore_cooldown, hit_source)


var audio_chime: AudioChime = null

# 鸭子类型兼容字段（供 eevo_player.gd 读取，严禁更名！）
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var phase: int = 1
var state: WormState = WormState.DORMANT
var is_defeated: bool = false
var permanently_defeated: bool = false
var is_parryable: bool = false
var is_telegraphing: bool = false
var attack_weight: StringName = &"light"
var stun_timer: float = 0.0

# 核心可观测状态（供 HUD 与冒烟测试校验）
var seg_count: int = START_SEGMENTS
var redirect_freeze_active: bool = false
var redirect_time_left: float = 0.0
var redirect_base_dir: Vector2 = Vector2.RIGHT
var redirect_aim_dir: Vector2 = Vector2.RIGHT
var last_redirect_clamped_deg: float = 0.0
var redirect_locked_fuse_idx: int = -1
var self_bite_count: int = 0
var last_self_bite_damage: int = 0
var last_self_bite_segments_removed: int = 0
var wall_fallback_count: int = 0
var last_wall_fallback_damage: int = 0
var cores_eaten_count: int = 0
var core_intercept_count: int = 0
var pillar_skid_count: int = 0
var lit_fuse_count: int = 0
var tail_spits_fired: int = 0
var lunge_count: int = 0

var _player_ref: EevoPlayer = null
var _cores_provider: Callable = Callable()
var _anchor_positions: Array[Vector2] = []
var _move_idx: int = 0
var _state_timer: float = 0.0
var _heading: Vector2 = Vector2.LEFT
var _coil_angle: float = 0.0
var _coil_center: Vector2 = Vector2(0.0, 11.0)
var _coil_dir: float = 1.0
var _lunge_dir: Vector2 = Vector2.LEFT
var _redirect_vel: Vector2 = Vector2.RIGHT
var _redirect_flight_timer: float = 0.0
var _redirect_elapsed: float = 0.0
var _redirect_last_ticks_usec: int = 0
var _redirect_require_lb_release: bool = false
var _redirect_require_b_release: bool = false
var _redirect_chime_was_down: bool = false
var _redirect_dash_was_down: bool = false
var _skid_cooldown: float = 0.0
var _seg_whip_cd: float = 0.0
var _seg_whip_was_fuse: bool = false
var _seg_whip_age: float = 99.0
var _tail_dmg_cd: float = 0.0
var _tail_spit_timer: float = 0.0
var _tail_spits_left: int = 0
var _tail_charging: bool = false
var _phase_trans_timer: float = 0.0
var _p2_triggered: bool = false
var _anim_time: float = 0.0
var _intro_calm_timer: float = 1.5
var _defeat_blend: float = 0.0
var _defeat_center: Vector2 = Vector2(0.0, 4.5)
var _hit_flash_timer: float = 0.0
var _hunted_core_ref: Node3D = null
var _pillar_expose_timer: float = 0.0

# 轨迹历史与体节数据
var _trail: Array[Vector3] = []
var _segments: Array[Dictionary] = [] # {idx, is_fuse, is_lit, cracked, node, proxy, body_mat, core_mat, halo_ring, halo_mat, pos}
var _seg_container: Node3D = null

# 视觉组件与材质
var _head_root: Node3D = null
var _jaw_upper: Node3D = null
var _jaw_lower: Node3D = null
var _head_eye_mat: StandardMaterial3D = null
var _head_brass_mat: StandardMaterial3D = null
var _head_parry_ring: MeshInstance3D = null
var _head_parry_mat: StandardMaterial3D = null
var _laser_sight: MeshInstance3D = null
var _laser_sight_mat: StandardMaterial3D = null
var _hunt_line: MeshInstance3D = null
var _hunt_line_mat: StandardMaterial3D = null
var _redirect_arc_root: Node3D = null
var _redirect_arc_fan: Array[MeshInstance3D] = []
var _redirect_arrow_pivot: Node3D = null
var _redirect_arrow_mat: StandardMaterial3D = null
var _redirect_lock_ring: MeshInstance3D = null
var _redirect_lock_mat: StandardMaterial3D = null
var _redirect_hint_label: Label3D = null
var _fuse_intro_label: Label3D = null
var _tail_warn_ring: MeshInstance3D = null
var _tail_warn_mat: StandardMaterial3D = null
var _stun_stars: Node3D = null
var _conduit_mat: StandardMaterial3D = null
var _conduit_rib_mat: StandardMaterial3D = null
var _conduit_plate_mat: StandardMaterial3D = null
var _porcelain_mat: StandardMaterial3D = null
var _plug_mat: StandardMaterial3D = null
var _plug_prong_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	collision_layer = 0
	collision_mask = 0
	_init_shared_materials()
	_build_head_visuals()
	_build_laser_and_redirect_vfx()
	_seg_container = Node3D.new()
	_seg_container.name = "CableSegments"
	_seg_container.top_level = true
	add_child(_seg_container)
	_init_coiled_trail_and_segments(START_SEGMENTS)


func _exit_tree() -> void:
	if redirect_freeze_active:
		redirect_freeze_active = false
		Engine.time_scale = 1.0


func _process(_delta: float) -> void:
	# B+LB 偏头真时停必须以真实墙上时钟推进，防 time_scale=0 冻住倒计时！
	if redirect_freeze_active and not is_defeated:
		var now_usec: int = Time.get_ticks_usec()
		var raw_dt: float = clampf(float(now_usec - _redirect_last_ticks_usec) / 1000000.0, 0.0, 0.1)
		_redirect_last_ticks_usec = now_usec
		_tick_redirect_freeze(raw_dt)


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_skid_cooldown = maxf(0.0, _skid_cooldown - delta)
	_seg_whip_cd = maxf(0.0, _seg_whip_cd - delta)
	_seg_whip_age += delta
	_tail_dmg_cd = maxf(0.0, _tail_dmg_cd - delta)
	_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
	_intro_calm_timer = maxf(0.0, _intro_calm_timer - delta)
	_pillar_expose_timer = maxf(0.0, _pillar_expose_timer - delta)

	if redirect_freeze_active:
		_tick_redirect_freeze(0.0)
		return

	if is_defeated:
		_tick_defeat_coil(delta)
		_update_visuals(delta)
		return

	if state == WormState.DORMANT:
		_update_segment_positions_from_trail()
		_update_visuals(delta)
		return

	if state == WormState.PHASE_TRANSITION:
		_phase_trans_timer -= delta
		# 过热转阶段抖动盘旋
		_coil_angle += delta * 2.2
		_move_head_toward(Vector2(cos(_coil_angle) * 6.5, 11.5 + sin(_coil_angle * 1.4) * 3.8), 8.5, delta)
		_update_segment_positions_from_trail()
		_update_visuals(delta)
		if _phase_trans_timer <= 0.0:
			_enter_state(WormState.COIL_ARC, 1.35)
		return

	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
		velocity = velocity.move_toward(Vector3.ZERO, 22.0 * delta)
		_is_parry_clear()
		if stun_timer <= 0.0 and (state == WormState.STUNNED or state == WormState.SKIDDING):
			_enter_next_move()
		_update_segment_positions_from_trail()
		_update_visuals(delta)
		return

	match state:
		WormState.HUNT_CORE:
			_tick_hunt_core(delta)
		WormState.COIL_ARC:
			_tick_coil_arc(delta)
		WormState.LUNGE_WINDUP:
			_tick_lunge_windup(delta)
		WormState.LUNGE_DASH:
			_tick_lunge_dash(delta)
		WormState.TAIL_SPIT:
			_tick_tail_spit(delta)
		WormState.REDIRECT_FLIGHT:
			_tick_redirect_flight(delta)
		_:
			_enter_next_move()

	_check_tail_contact_damage()
	_check_player_jet_slam_on_fuses()
	_update_segment_positions_from_trail()
	_update_visuals(delta)


## ── 对外接口与总控装配 ──
func setup_arena_refs(player_node: EevoPlayer, cores_cb: Callable, anchors: Array[Vector2]) -> void:
	_player_ref = player_node
	_cores_provider = cores_cb
	_anchor_positions = anchors


func wake_up() -> void:
	if is_defeated or state != WormState.DORMANT:
		return
	_refresh_lit_fuses()
	_enter_state(WormState.HUNT_CORE, 4.2)
	hp_changed.emit(hp, max_hp, phase)
	segment_count_changed.emit(seg_count)


func force_retry_reset() -> void:
	if redirect_freeze_active:
		redirect_freeze_active = false
		Engine.time_scale = 1.0
	hp = MAX_HP
	phase = 1
	_p2_triggered = false
	is_defeated = false
	permanently_defeated = false
	is_parryable = false
	is_telegraphing = false
	attack_weight = &"light"
	stun_timer = 0.0
	_move_idx = 0
	_skid_cooldown = 0.0
	_seg_whip_cd = 0.0
	_seg_whip_was_fuse = false
	_seg_whip_age = 99.0
	_tail_dmg_cd = 0.0
	_tail_charging = false
	_hit_flash_timer = 0.0
	_intro_calm_timer = 1.5
	_pillar_expose_timer = 0.0
	_hunted_core_ref = null
	_defeat_blend = 0.0
	_redirect_flight_timer = 0.0
	_redirect_elapsed = 0.0
	redirect_locked_fuse_idx = -1
	self_bite_count = 0
	last_self_bite_damage = 0
	last_self_bite_segments_removed = 0
	wall_fallback_count = 0
	last_wall_fallback_damage = 0
	cores_eaten_count = 0
	core_intercept_count = 0
	pillar_skid_count = 0
	tail_spits_fired = 0
	lunge_count = 0
	velocity = Vector3.ZERO
	if _conduit_rib_mat != null:
		_conduit_rib_mat.albedo_color = Color(0.26, 0.31, 0.38)
		_conduit_rib_mat.emission_enabled = false
	_init_coiled_trail_and_segments(START_SEGMENTS)
	if _redirect_arc_root != null:
		_redirect_arc_root.visible = false
	if _redirect_lock_ring != null:
		_redirect_lock_ring.visible = false
	if _laser_sight != null:
		_laser_sight.visible = false
	if _hunt_line != null:
		_hunt_line.visible = false
	if _head_parry_ring != null:
		_head_parry_ring.visible = false
	_enter_state(WormState.HUNT_CORE, 4.0)
	hp_changed.emit(hp, max_hp, phase)
	segment_count_changed.emit(seg_count)


func get_hit_center() -> Vector3:
	return Vector3(global_position.x, global_position.y, 0.0)


func get_hit_half_extents() -> Vector2:
	return HEAD_HALF_EXTENTS


func get_attack_weight() -> StringName:
	return attack_weight


func allows_safe_bounce() -> bool:
	return true


func get_heavy_impact_response() -> Dictionary:
	# 只有弹反、自咬或 B+RB 撞爆已裂扣才奖爆槽；硬撞铜头给 2 伤但不白嫖无限爆槽！
	return {"preserve_vx": false, "bounce_vy": 6.0, "grant_overcharge": false}


func get_hunted_core() -> Node3D:
	if _hunted_core_ref != null and is_instance_valid(_hunted_core_ref) and not _hunted_core_ref.is_queued_for_deletion():
		return _hunted_core_ref
	return null


## 当玩家当着缆蜈的面抢碎它正在追的 ◆ 电容芯时触发：扑空发愣 0.55s，露出破绽！
func notify_core_destroyed(core_node: Node3D) -> bool:
	if is_defeated or core_node == null:
		return false
	var was_hunted: bool = (state == WormState.HUNT_CORE and _hunted_core_ref == core_node)
	var dist: float = Vector2(global_position.x - core_node.global_position.x, global_position.y - core_node.global_position.y).length()
	if was_hunted:
		_hunted_core_ref = null
	if was_hunted and dist <= CORE_INTERCEPT_RADIUS and state == WormState.HUNT_CORE:
		core_intercept_count += 1
		_pillar_expose_timer = 1.6
		apply_stun(CORE_INTERCEPT_STUN)
		spark_burst_requested.emit(global_position, 10, Color(0.32, 0.96, 1.0))
		if audio_chime != null:
			audio_chime.play_guard_break_clack()
		boss_feedback.emit("抢断目标电容芯！缆蜈扑空发愣，快劈亮扣！", Color(0.42, 0.98, 1.0))
		return true
	return false


func get_tail_world_pos() -> Vector3:
	if _segments.is_empty():
		return global_position
	return _segments[_segments.size() - 1]["pos"] as Vector3


func get_fuse_world_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for seg in _segments:
		if bool(seg["is_fuse"]):
			out.append(seg["pos"] as Vector3)
	return out


func get_lit_fuse_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for seg in _segments:
		if bool(seg["is_fuse"]) and bool(seg["is_lit"]):
			out.append(seg["pos"] as Vector3)
	return out


func get_segment_world_pos(idx: int) -> Vector3:
	if idx < 0 or idx >= _segments.size():
		return global_position
	return _segments[idx]["pos"] as Vector3


func is_segment_fuse(idx: int) -> bool:
	if idx < 0 or idx >= _segments.size():
		return false
	return bool(_segments[idx]["is_fuse"])


func is_segment_cracked(idx: int) -> bool:
	if idx < 0 or idx >= _segments.size():
		return false
	return bool(_segments[idx]["cracked"])


func get_state_display_text() -> String:
	if is_defeated:
		return "温和盘缆休眠"
	if redirect_freeze_active:
		return "B+LB 偏头真时停！(±120°)"
	match state:
		WormState.HUNT_CORE:
			return "游猎抢吃 ◆ 电容芯"
		WormState.COIL_ARC:
			return "U 弯盘弧暴露熔断扣"
		WormState.LUNGE_WINDUP:
			return "红激光焊钳重扑前摇! [B+LB]"
		WormState.LUNGE_DASH:
			return "焊钳直线重扑! [B+LB]"
		WormState.TAIL_SPIT:
			return "尾插甩电丸 [LB 吞弹]"
		WormState.SKIDDING:
			return "擦撞铜锚柱打滑!"
		WormState.STUNNED:
			return "过载震晕 %.1fs" % stun_timer
		WormState.REDIRECT_FLIGHT:
			return "甩头猛冲自咬中!"
		WormState.PHASE_TRANSITION:
			return "过热卸压 · 转 0.0g!"
		_:
			return "待机"


## ── 伤害与交互统一入口 ──
func take_damage(amount: int, _hit_dir: Vector3 = Vector3.ZERO, cause_stun: bool = false, _ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated:
		return false
	# LT 爆槽大招交给总控做全场 ◆ 爆破 + 8~10 HP + 1.8s 震晕，避免重复叠伤！
	if String(hit_source).begins_with("ultimate_"):
		overload_requested.emit()
		return false
	if amount <= 0:
		return false
	var applied: int = amount
	if hit_source == &"swallow_shot":
		applied = SWALLOW_FUSE_DMG
	elif hit_source == &"whip":
		applied = WHIP_SHELL_DMG
	_apply_hp_loss(applied, hit_source)
	if cause_stun and state != WormState.REDIRECT_FLIGHT and state != WormState.REDIRECT_FREEZE:
		apply_stun(0.55)
	return true


## 供段体代理调用：哑黑壳无伤踩背 pogo(1 HP)，琥珀扣砍裂(2 HP)
func handle_segment_hit(seg_idx: int, _amount: int, _hit_dir: Vector3, _cause_stun: bool, _ignore_cooldown: bool, hit_source: StringName) -> bool:
	if is_defeated or seg_idx <= 0 or seg_idx >= _segments.size() - 1:
		return false
	var src_str: String = String(hit_source)
	if src_str.begins_with("ultimate_"):
		overload_requested.emit()
		return false
	if hit_source == &"stomp":
		# 踩哑黑背只弹性 pogo 不掉血不伤玩家
		return false

	var seg: Dictionary = _segments[seg_idx]
	var is_fuse: bool = bool(seg["is_fuse"])
	var pos: Vector3 = seg["pos"] as Vector3

	if hit_source == &"whip":
		if _seg_whip_cd > 0.0:
			# 同一挥鞭若先刮到黑壳、紧接着又扫到亮扣，允许补差价升级成劈裂琥珀扣！
			if is_fuse and not _seg_whip_was_fuse and _seg_whip_age <= 0.08:
				_seg_whip_was_fuse = true
				seg["cracked"] = true
				_segments[seg_idx] = seg
				_apply_hp_loss(WHIP_FUSE_DMG - WHIP_SHELL_DMG, &"whip_fuse")
				spark_burst_requested.emit(pos, 10, Color(1.0, 0.72, 0.22))
				boss_feedback.emit("劈裂琥珀熔断扣！可再用 B+RB 撞爆或 LB 弹丸狙爆！", Color(1.0, 0.80, 0.28))
				return true
			return true
		_seg_whip_cd = 0.24
		_seg_whip_age = 0.0
		_seg_whip_was_fuse = is_fuse
		if is_fuse:
			seg["cracked"] = true
			_segments[seg_idx] = seg
			_apply_hp_loss(WHIP_FUSE_DMG, &"whip_fuse")
			spark_burst_requested.emit(pos, 10, Color(1.0, 0.72, 0.22))
			boss_feedback.emit("劈裂琥珀熔断扣！-%d HP（可用 B+RB / LB 弹丸重炸！）" % WHIP_FUSE_DMG, Color(1.0, 0.80, 0.28))
		else:
			_apply_hp_loss(WHIP_SHELL_DMG, &"whip_shell")
			spark_burst_requested.emit(pos, 5, Color(0.84, 0.90, 0.96))
		return true

	if hit_source == &"swallow_shot":
		if is_fuse:
			var dmg: int = SWALLOW_CRACKED_FUSE_DMG if bool(seg["cracked"]) else SWALLOW_FUSE_DMG
			seg["cracked"] = true
			_segments[seg_idx] = seg
			_apply_hp_loss(dmg, &"swallow_fuse")
			spark_burst_requested.emit(pos, 14, Color(0.45, 0.98, 0.92))
			boss_feedback.emit("D-60 狙爆琥珀熔断扣！-%d HP！" % dmg, Color(0.46, 0.98, 0.92))
			return true
		_apply_hp_loss(SWALLOW_FUSE_DMG, &"swallow_body")
		return true

	return false


## 供总控的 D-60 反吐弹精确击中检测使用
func hit_fuse_by_swallow_shot(seg_idx: int) -> int:
	if is_defeated or seg_idx <= 0 or seg_idx >= _segments.size() - 1:
		return 0
	var seg: Dictionary = _segments[seg_idx]
	if not bool(seg["is_fuse"]):
		return 0
	var was_cracked: bool = bool(seg["cracked"])
	var was_lit: bool = bool(seg["is_lit"])
	var dmg: int = SWALLOW_CRACKED_FUSE_DMG if was_cracked else SWALLOW_FUSE_DMG
	seg["cracked"] = true
	_segments[seg_idx] = seg
	_apply_hp_loss(dmg, &"swallow_fuse")
	if was_lit and not is_defeated and state != WormState.PHASE_TRANSITION:
		apply_stun(SWALLOW_LIT_FUSE_STUN)
	spark_burst_requested.emit(seg["pos"] as Vector3, 14, Color(0.45, 0.98, 0.92))
	boss_feedback.emit("吞弹狙爆琥珀扣！-%d HP%s" % [dmg, " · 短暂过载发愣！" if was_lit else "！"], Color(0.46, 0.98, 0.92))
	return dmg


func apply_stun(duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	stun_timer = maxf(stun_timer, duration)
	is_parryable = false
	is_telegraphing = false
	if state != WormState.PHASE_TRANSITION:
		_enter_state(WormState.STUNNED, stun_timer)


## 总控 LT 过载短路环专用入口（保证精准 8–10 HP + 1.8s 震晕）
func apply_overload_short_circuit(damage: int, stun_sec: float = 1.8) -> void:
	if is_defeated:
		return
	_apply_hp_loss(damage, &"lt_overload")
	if not is_defeated:
		apply_stun(stun_sec)
		spark_burst_requested.emit(global_position, 18, Color(0.38, 0.96, 1.0))


## 由吃 ◆ 电容芯触发：虫身物理变长 1 节（上限 15）
func grow_segment(core_pos: Vector3) -> void:
	if is_defeated:
		return
	cores_eaten_count += 1
	if seg_count < MAX_SEGMENTS:
		seg_count += 1
		_rebuild_segments_keep_trail(seg_count)
		segment_count_changed.emit(seg_count)
		spark_burst_requested.emit(core_pos, 10, Color(0.28, 0.94, 1.0))
		boss_feedback.emit("缆蜈吞下 ◆ 电容芯！体节增长至 %d / %d！" % [seg_count, MAX_SEGMENTS], Color(1.0, 0.62, 0.24))


## B+LB 迎头重钟弹反回调：进入 0.95s 真时停 + ±120° 金色甩头瞄准弧！
func on_heavy_parried(player_pos: Vector3, aim_dir: Vector3) -> void:
	if is_defeated:
		return
	var incoming: Vector2 = _lunge_dir
	if incoming.length_squared() < 0.01:
		var fallback := Vector2(player_pos.x - global_position.x, player_pos.y - global_position.y)
		incoming = fallback.normalized() if fallback.length_squared() > 0.01 else Vector2.LEFT
	# 顺着 U 弯反弹回去的方向为 0°，允许 ±120° 大角度自由甩向自身琥珀扣！
	_begin_redirect_freeze(-incoming, Vector2(aim_dir.x, aim_dir.y))


func on_parried(_player_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if parry_tier == &"heavy":
		on_heavy_parried(_player_pos, Vector3(-_lunge_dir.x, -_lunge_dir.y, 0.0))
	else:
		apply_stun(0.85)


## 测试与手感均共用此入口：强行进入 B+LB 偏头真时停
func begin_lunge_for_test(dir: Vector2) -> void:
	_lunge_dir = dir.normalized() if dir.length_squared() > 0.001 else Vector2.LEFT
	_heading = _lunge_dir
	_enter_state(WormState.LUNGE_DASH, LUNGE_DURATION)
	is_parryable = true
	is_telegraphing = true
	attack_weight = &"heavy"


func _begin_redirect_freeze(base_dir: Vector2, _initial_hint: Vector2) -> void:
	is_parryable = false
	is_telegraphing = false
	attack_weight = &"light"
	redirect_freeze_active = true
	redirect_time_left = REDIRECT_FREEZE_DURATION
	_redirect_elapsed = 0.0
	redirect_base_dir = base_dir.normalized() if base_dir.length_squared() > 0.001 else Vector2.RIGHT
	redirect_aim_dir = _compute_default_redirect_dir(redirect_base_dir)
	last_redirect_clamped_deg = rad_to_deg(absf(redirect_base_dir.angle_to(redirect_aim_dir)))
	redirect_locked_fuse_idx = _predict_redirect_fuse_hit(redirect_aim_dir)
	_redirect_last_ticks_usec = Time.get_ticks_usec()
	_redirect_require_lb_release = Input.is_action_pressed(&"bell_tuck")
	_redirect_require_b_release = Input.is_action_pressed(&"iron_ball")
	_redirect_chime_was_down = Input.is_action_pressed(&"chime")
	_redirect_dash_was_down = Input.is_action_pressed(&"dash_jet")
	state = WormState.REDIRECT_FREEZE
	Engine.time_scale = 0.0
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	_update_redirect_arc_visual()
	boss_feedback.emit("重钟偏头真时停！推方向瞄准腰间琥珀扣，松键甩头爆扣！", Color(1.0, 0.90, 0.28))


func _predict_redirect_fuse_hit(aim_dir: Vector2) -> int:
	var head_2d := Vector2(global_position.x, global_position.y)
	var dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var best_idx: int = -1
	var best_dist: float = INF
	for i in range(2, _segments.size() - 1):
		var seg: Dictionary = _segments[i]
		if not bool(seg["is_fuse"]):
			continue
		var p3: Vector3 = seg["pos"] as Vector3
		var to_fuse := Vector2(p3.x, p3.y) - head_2d
		var proj: float = to_fuse.dot(dir)
		if proj <= 0.6:
			continue
		var perp_dist: float = absf(to_fuse.x * dir.y - to_fuse.y * dir.x)
		if perp_dist <= SELF_BITE_RADIUS + 0.55 and proj < best_dist:
			best_dist = proj
			best_idx = i
	return best_idx


func _compute_default_redirect_dir(base_dir: Vector2) -> Vector2:
	# 默认指向离车头最近、位于 ±120° 内的发光琥珀扣（优先 lit）
	var head_2d := Vector2(global_position.x, global_position.y)
	var best_dir: Vector2 = base_dir
	var best_score: float = -9999.0
	for seg in _segments:
		var idx: int = int(seg["idx"])
		if idx < 2 or not bool(seg["is_fuse"]):
			continue
		var p3: Vector3 = seg["pos"] as Vector3
		var to_fuse := Vector2(p3.x, p3.y) - head_2d
		var dist: float = to_fuse.length()
		if dist < 0.8:
			continue
		var dir: Vector2 = to_fuse / dist
		var ang_abs: float = absf(base_dir.angle_to(dir))
		if ang_abs <= REDIRECT_MAX_ANGLE_RAD:
			var lit_bonus: float = 10.0 if bool(seg["is_lit"]) else 0.0
			var score: float = lit_bonus - dist * 0.4 - ang_abs * 1.5
			if score > best_score:
				best_score = score
				best_dir = dir
	return best_dir.normalized()


func set_redirect_manual_aim(manual_dir: Vector2) -> void:
	if manual_dir.length_squared() < 0.0001:
		return
	redirect_aim_dir = clamp_redirect_direction(manual_dir, redirect_base_dir)
	last_redirect_clamped_deg = rad_to_deg(absf(redirect_base_dir.angle_to(redirect_aim_dir)))
	redirect_locked_fuse_idx = _predict_redirect_fuse_hit(redirect_aim_dir)
	_update_redirect_arc_visual()


static func clamp_redirect_direction(desired: Vector2, base: Vector2) -> Vector2:
	var b: Vector2 = base.normalized() if base.length_squared() > 0.0001 else Vector2.RIGHT
	var d: Vector2 = desired.normalized() if desired.length_squared() > 0.0001 else b
	var diff: float = b.angle_to(d)
	var clamped: float = clampf(diff, -REDIRECT_MAX_ANGLE_RAD, REDIRECT_MAX_ANGLE_RAD)
	return b.rotated(clamped).normalized()


func _tick_redirect_freeze(raw_dt: float) -> void:
	if not redirect_freeze_active:
		return
	var aim_2d: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_down", &"move_up")
	if aim_2d.length_squared() > 0.0225:
		set_redirect_manual_aim(aim_2d)

	var holding_lb: bool = Input.is_action_pressed(&"bell_tuck")
	var holding_b: bool = Input.is_action_pressed(&"iron_ball")
	if holding_lb:
		_redirect_require_lb_release = true
	if holding_b:
		_redirect_require_b_release = true
	var released_fire: bool = (_redirect_elapsed >= REDIRECT_MIN_AIM_TIME) and (
		(_redirect_require_lb_release and not holding_lb) or (_redirect_require_b_release and not holding_b)
	)

	var holding_chime: bool = Input.is_action_pressed(&"chime")
	var just_chime: bool = holding_chime and not _redirect_chime_was_down
	_redirect_chime_was_down = holding_chime

	var holding_dash: bool = Input.is_action_pressed(&"dash_jet")
	var just_dash: bool = holding_dash and not _redirect_dash_was_down
	_redirect_dash_was_down = holding_dash

	if raw_dt > 0.0:
		_redirect_elapsed += raw_dt
		redirect_time_left = maxf(0.0, redirect_time_left - raw_dt)
	_update_redirect_arc_visual()

	if released_fire or just_chime or just_dash or redirect_time_left <= 0.0:
		confirm_redirect_launch(redirect_aim_dir)


## 解冻真时停并沿夹角 ≤ ±120° 的瞄准方向甩飞焊钳车头！
func confirm_redirect_launch(manual_dir: Vector2 = Vector2.ZERO) -> void:
	if manual_dir.length_squared() > 0.0001:
		redirect_aim_dir = clamp_redirect_direction(manual_dir, redirect_base_dir)
		last_redirect_clamped_deg = rad_to_deg(absf(redirect_base_dir.angle_to(redirect_aim_dir)))
		redirect_locked_fuse_idx = _predict_redirect_fuse_hit(redirect_aim_dir)
	redirect_freeze_active = false
	redirect_time_left = 0.0
	_redirect_elapsed = 0.0
	Engine.time_scale = 1.0
	if _redirect_arc_root != null:
		_redirect_arc_root.visible = false
	if _redirect_lock_ring != null:
		_redirect_lock_ring.visible = false
	_redirect_vel = redirect_aim_dir.normalized() * REDIRECT_FLIGHT_SPEED
	_heading = redirect_aim_dir.normalized()
	_redirect_flight_timer = REDIRECT_FLIGHT_MAX_TIME
	state = WormState.REDIRECT_FLIGHT
	is_parryable = false
	is_telegraphing = false
	attack_weight = &"light"
	if audio_chime != null:
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.28, 0.16)


## ── 四招状态机驱动 ──
func _enter_state(new_state: WormState, duration: float) -> void:
	state = new_state
	_state_timer = duration
	is_parryable = false
	is_telegraphing = false
	_tail_charging = false
	attack_weight = &"heavy" if (new_state == WormState.LUNGE_WINDUP or new_state == WormState.LUNGE_DASH) else &"light"
	if _laser_sight != null:
		_laser_sight.visible = false
	if _hunt_line != null and new_state != WormState.HUNT_CORE:
		_hunt_line.visible = false
	if _head_parry_ring != null:
		_head_parry_ring.visible = false


func _enter_next_move() -> void:
	var move_name: StringName = MOVE_CYCLE[_move_idx % MOVE_CYCLE.size()]
	_move_idx += 1
	match move_name:
		&"HUNT_CORE":
			_enter_state(WormState.HUNT_CORE, 3.6 if phase == 1 else 3.0)
		&"COIL_ARC":
			_coil_dir = -1.0 if randf() < 0.5 else 1.0
			_coil_center = Vector2(
				clampf((_player_ref.global_position.x if _player_ref != null else 0.0) * 0.35, -4.5, 4.5),
				10.5 if phase == 2 else 9.0
			)
			_coil_angle = atan2(global_position.y - _coil_center.y, global_position.x - _coil_center.x)
			_enter_state(WormState.COIL_ARC, 2.1 if phase == 1 else 1.8)
		&"TAIL_SPIT":
			_tail_spits_left = 2 if phase == 2 else 1
			_tail_spit_timer = 0.28
			_enter_state(WormState.TAIL_SPIT, 1.55 if phase == 1 else 1.85)
		&"WELDER_LUNGE":
			lunge_count += 1
			_update_lunge_aim()
			_enter_state(WormState.LUNGE_WINDUP, LUNGE_WINDUP_P2 if phase == 2 else LUNGE_WINDUP_P1)
			is_telegraphing = true
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()


func _tick_hunt_core(delta: float) -> void:
	_state_timer -= delta
	var target: Vector2 = Vector2(cos(_anim_time * 0.8) * 9.0, 10.5 + sin(_anim_time * 1.1) * 5.0)
	var target_core: Node3D = _find_nearest_core()
	_hunted_core_ref = target_core
	if target_core != null:
		target = Vector2(target_core.global_position.x, target_core.global_position.y)
	elif _player_ref != null:
		target = Vector2(_player_ref.global_position.x, clampf(_player_ref.global_position.y + 3.2, 4.2, 20.0))

	# 无芯可追时立刻缩短游猎阶段，直接切下一招，杜绝空场发呆！
	if target_core == null:
		_state_timer = minf(_state_timer, 0.55)
	var base_spd: float = SPEED_HUNT_P2 if phase == 2 else SPEED_HUNT_P1
	var spd: float = base_spd * (0.62 if _intro_calm_timer > 0.0 else 1.0)
	_move_head_toward(_apply_gentle_player_avoidance(target), spd, delta)

	# 检测抢吃 ◆ 电容芯
	if target_core != null and is_instance_valid(target_core):
		var d: float = Vector2(global_position.x - target_core.global_position.x, global_position.y - target_core.global_position.y).length()
		if d <= CORE_EAT_RADIUS:
			_hunted_core_ref = null
			core_eaten.emit(target_core)
			_state_timer = minf(_state_timer, 0.35)

	if _state_timer <= 0.0:
		_hunted_core_ref = null
		_enter_next_move()


func _tick_coil_arc(delta: float) -> void:
	_state_timer -= delta
	_coil_angle += _coil_dir * delta * (1.85 if phase == 1 else 2.25)
	var rx: float = 8.4 if phase == 1 else 9.2
	var ry: float = 5.6 if phase == 1 else 6.8
	var target := Vector2(
		clampf(_coil_center.x + cos(_coil_angle) * rx, ARENA_MIN_X + 1.5, ARENA_MAX_X - 1.5),
		clampf(_coil_center.y + sin(_coil_angle * 1.15) * ry, ARENA_MIN_Y + 1.5, ARENA_MAX_Y - 1.5)
	)
	var spd: float = SPEED_COIL_P2 if phase == 2 else SPEED_COIL_P1
	_move_head_toward(_apply_gentle_player_avoidance(target), spd, delta)
	if _state_timer <= 0.0:
		_enter_next_move()


func _tick_lunge_windup(delta: float) -> void:
	_state_timer -= delta
	# 蓄力前段微调红激光锁向玩家，最后 0.16s 锁死方向并闪白金提示窗！
	if _state_timer > 0.16:
		_update_lunge_aim()
	is_parryable = _state_timer <= 0.22
	is_telegraphing = is_parryable
	# 略微后缩蓄力做出攻击前摇感
	var back_pos := Vector2(global_position.x, global_position.y) - _lunge_dir * 0.75 * delta
	_set_head_pos(back_pos)
	_heading = _lunge_dir
	if _state_timer <= 0.0:
		_enter_state(WormState.LUNGE_DASH, LUNGE_DURATION)
		is_parryable = true
		is_telegraphing = true
		attack_weight = &"heavy"
		if audio_chime != null:
			audio_chime.play_cannon_fire()


func _tick_lunge_dash(delta: float) -> void:
	_state_timer -= delta
	is_parryable = true
	is_telegraphing = true
	attack_weight = &"heavy"
	var spd: float = LUNGE_SPEED_P2 if phase == 2 else LUNGE_SPEED_P1
	var next_pos := Vector2(global_position.x, global_position.y) + _lunge_dir * spd * delta

	# 检查擦撞甲板双铜锚柱 → 短暂打滑迸火花！
	if _skid_cooldown <= 0.0:
		for anc in _anchor_positions:
			if next_pos.distance_to(anc) <= PILLAR_SKID_RADIUS:
				_trigger_pillar_skid(anc)
				return

	var hit_wall: bool = (
		next_pos.x <= ARENA_MIN_X
		or next_pos.x >= ARENA_MAX_X
		or next_pos.y <= ARENA_MIN_Y
		or next_pos.y >= ARENA_MAX_Y
	)
	_set_head_pos(next_pos)
	_heading = _lunge_dir
	if hit_wall or _state_timer <= 0.0:
		if hit_wall:
			spark_burst_requested.emit(global_position, 10, Color(1.0, 0.74, 0.26))
			camera_shake_requested.emit(0.18, 0.12)
		_enter_next_move()


func _trigger_pillar_skid(anchor_pos: Vector2) -> void:
	pillar_skid_count += 1
	_skid_cooldown = 1.6
	_pillar_expose_timer = 1.8
	stun_timer = PILLAR_SKID_STUN
	state = WormState.SKIDDING
	is_parryable = false
	is_telegraphing = false
	attack_weight = &"light"
	spark_burst_requested.emit(Vector3(anchor_pos.x, anchor_pos.y, 0.0), 14, Color(1.0, 0.86, 0.30))
	if audio_chime != null:
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.22, 0.14)
	boss_feedback.emit("焊钳擦过铜锚柱打滑！快劈亮起来的琥珀扣！", Color(1.0, 0.86, 0.34))


func _tick_tail_spit(delta: float) -> void:
	_state_timer -= delta
	# 边缓游盘身边甩尾吐电丸（发射前先闪烁蓄电预警，杜绝冷枪）
	_coil_angle += delta * 1.45
	var target := Vector2(cos(_coil_angle) * 8.2, 11.2 + sin(_coil_angle * 1.3) * 4.6)
	_move_head_toward(_apply_gentle_player_avoidance(target), 7.2, delta)

	_tail_spit_timer -= delta
	_tail_charging = _tail_spits_left > 0 and _tail_spit_timer <= TAIL_SPIT_CHARGE_TIME and _tail_spit_timer > 0.0
	if _tail_spits_left > 0 and _tail_spit_timer <= 0.0:
		_tail_spits_left -= 1
		_tail_charging = false
		_tail_spit_timer = 0.72
		_fire_tail_electric_pellet()

	if _state_timer <= 0.0:
		_tail_charging = false
		_enter_next_move()


func _fire_tail_electric_pellet() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var tail_pos: Vector3 = get_tail_world_pos()
	var aim_target: Vector3 = _player_ref.global_position if _player_ref != null else Vector3(0.0, 1.5, 0.0)
	var dir_3d := Vector3(aim_target.x - tail_pos.x, aim_target.y - tail_pos.y, 0.0)
	if dir_3d.length_squared() < 0.01:
		dir_3d = Vector3.LEFT
	dir_3d = dir_3d.normalized()

	var proj := EnemyProjectile.new()
	proj.name = "TailElectricPellet"
	proj.can_parry = true
	proj.can_swallow = true
	proj.owner_enemy = self

	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.34
	cs.shape = sph
	proj.add_child(cs)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var sm := SphereMesh.new()
	sm.radius = 0.34
	sm.height = 0.68
	orb.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.28, 0.94, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.80, 0.24)
	mat.emission_energy_multiplier = 3.2
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	proj.global_position = Vector3(tail_pos.x, tail_pos.y, 0.0) + dir_3d * 0.85
	proj.velocity = dir_3d * (9.4 if phase == 1 else 11.0)
	tail_spits_fired += 1
	projectile_spawned.emit(proj)
	spark_burst_requested.emit(tail_pos, 6, Color(0.32, 0.96, 1.0))


func _tick_redirect_flight(delta: float) -> void:
	_redirect_flight_timer -= delta
	var cur := Vector2(global_position.x, global_position.y)
	var next_pos: Vector2 = cur + _redirect_vel * delta
	_set_head_pos(next_pos)
	_heading = _redirect_vel.normalized()

	# 1. 检测自咬自身琥珀熔断扣（跳过 idx < 2 贴喉处，防无瞄准秒自撞）
	for i in range(2, _segments.size() - 1):
		var seg: Dictionary = _segments[i]
		if not bool(seg["is_fuse"]):
			continue
		var s_pos3: Vector3 = seg["pos"] as Vector3
		var s_pos := Vector2(s_pos3.x, s_pos3.y)
		if next_pos.distance_to(s_pos) <= SELF_BITE_RADIUS:
			_resolve_self_bite_burst(i)
			return

	# 2. 撞击四周墙面或超时 → 5–6 HP 保底撞壁伤 + 短暂震晕
	var hit_wall: bool = (
		next_pos.x <= ARENA_MIN_X
		or next_pos.x >= ARENA_MAX_X
		or next_pos.y <= ARENA_MIN_Y
		or next_pos.y >= ARENA_MAX_Y
	)
	if hit_wall or _redirect_flight_timer <= 0.0:
		_resolve_wall_fallback_slam()


func _resolve_self_bite_burst(hit_fuse_idx: int) -> void:
	self_bite_count += 1
	var hit_cracked: bool = hit_fuse_idx >= 0 and hit_fuse_idx < _segments.size() and bool(_segments[hit_fuse_idx]["cracked"])
	# 连环炸断 3–5 节（受当前体节数限制，保底留 MIN_SEGMENTS=4 保持头/身/扣/尾结构完整！）
	var max_removable: int = maxi(0, seg_count - MIN_SEGMENTS)
	var target_remove: int = 5 if seg_count >= 11 else (4 if seg_count >= 9 else 3)
	var removed: int = mini(target_remove, max_removable)
	# 即使已经最短 4 节，逻辑仍记 3 段爆破视觉与 12 HP 保底！咬到已裂扣额外 +2 HP（封顶 16）！
	var visual_burst_count: int = clampi(removed if removed >= 3 else 3, 3, 5)
	var crack_bonus: int = 2 if hit_cracked else 0
	var damage: int = clampi(12 + (visual_burst_count - 3) * 2 + crack_bonus, 12, 16)

	var blast_positions: Array[Vector3] = []
	var half: int = visual_burst_count / 2
	var start_idx: int = clampi(hit_fuse_idx - half, 1, maxi(1, _segments.size() - 2))
	var end_idx: int = mini(_segments.size() - 2, start_idx + visual_burst_count - 1)
	for idx in range(start_idx, end_idx + 1):
		var bp: Vector3 = _segments[idx]["pos"] as Vector3
		blast_positions.append(bp)
		spark_burst_requested.emit(bp, 14, Color(1.0, 0.72, 0.18))

	last_self_bite_damage = damage
	last_self_bite_segments_removed = removed

	if removed > 0:
		seg_count = maxi(MIN_SEGMENTS, seg_count - removed)
		_rebuild_segments_keep_trail(seg_count)
		segment_count_changed.emit(seg_count)

	if _player_ref != null:
		_player_ref.gain_overcharge(1)

	# 先发断节信号（仅在结算前已是 P2 时掉落临时电桩，防止击破 P1 的那一下抢掉 P2 电桩偷袭！）
	if phase >= 2:
		segments_blasted.emit(blast_positions, visual_burst_count)
	_apply_hp_loss(damage, &"self_bite")
	if audio_chime != null:
		audio_chime.play_jackpot_chime()
	hitstop_requested.emit(0.06)
	camera_shake_requested.emit(0.45, 0.28)
	boss_feedback.emit("★ 自咬爆扣！连爆 %d 节 -%d HP · +1 爆槽！" % [visual_burst_count, damage], Color(1.0, 0.90, 0.26))
	if not is_defeated and state != WormState.PHASE_TRANSITION:
		apply_stun(1.45)


func _resolve_wall_fallback_slam() -> void:
	wall_fallback_count += 1
	last_wall_fallback_damage = WALL_FALLBACK_DAMAGE
	_apply_hp_loss(WALL_FALLBACK_DAMAGE, &"redirect_wall_miss")
	spark_burst_requested.emit(global_position, 14, Color(1.0, 0.62, 0.22))
	if audio_chime != null:
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.28, 0.18)
	boss_feedback.emit("甩头撞墙保底！-%d HP + 震晕！" % WALL_FALLBACK_DAMAGE, Color(1.0, 0.74, 0.30))
	if not is_defeated and state != WormState.PHASE_TRANSITION:
		apply_stun(WALL_FALLBACK_STUN)


## ── 伤害结算、P1→P2 硬锁 48 HP 与温柔盘缆谢幕 ──
func _apply_hp_loss(amount: int, _source: StringName) -> void:
	if is_defeated or amount <= 0:
		return
	var next_hp: int = hp - amount
	if phase == 1 and next_hp <= PHASE_2_THRESHOLD:
		hp = PHASE_2_THRESHOLD
		_hit_flash_timer = 0.18
		hp_changed.emit(hp, max_hp, phase)
		_enter_phase_2()
		return
	hp = maxi(0, next_hp)
	_hit_flash_timer = 0.16
	hp_changed.emit(hp, max_hp, phase)
	if hp <= 0:
		_enter_defeat()


func _enter_phase_2() -> void:
	if _p2_triggered:
		return
	_p2_triggered = true
	phase = 2
	is_parryable = false
	is_telegraphing = false
	attack_weight = &"light"
	stun_timer = 0.0
	_tail_charging = false
	_hunted_core_ref = null
	if _laser_sight != null:
		_laser_sight.visible = false
	if _hunt_line != null:
		_hunt_line.visible = false
	if _head_parry_ring != null:
		_head_parry_ring.visible = false
	if _conduit_rib_mat != null:
		_conduit_rib_mat.albedo_color = Color(0.56, 0.36, 0.22)
		_conduit_rib_mat.emission_enabled = true
		_conduit_rib_mat.emission = Color(0.75, 0.34, 0.12)
		_conduit_rib_mat.emission_energy_multiplier = 0.45
	_phase_trans_timer = 1.05
	state = WormState.PHASE_TRANSITION
	_refresh_lit_fuses()
	phase_changed.emit(2)
	if audio_chime != null:
		audio_chime.play_ultimate_blast()
	camera_shake_requested.emit(0.36, 0.26)
	boss_feedback.emit("P2 过热单虫！全舱切 0.0g · 双琥珀扣齐亮！", Color(1.0, 0.44, 0.20))


func _enter_defeat() -> void:
	if is_defeated:
		return
	is_defeated = true
	permanently_defeated = true
	is_parryable = false
	is_telegraphing = false
	stun_timer = 0.0
	if redirect_freeze_active:
		redirect_freeze_active = false
		Engine.time_scale = 1.0
	if _redirect_arc_root != null:
		_redirect_arc_root.visible = false
	if _redirect_lock_ring != null:
		_redirect_lock_ring.visible = false
	if _laser_sight != null:
		_laser_sight.visible = false
	if _hunt_line != null:
		_hunt_line.visible = false
	if _head_parry_ring != null:
		_head_parry_ring.visible = false
	if _tail_warn_ring != null:
		_tail_warn_ring.visible = false
	if _fuse_intro_label != null:
		_fuse_intro_label.visible = false
	state = WormState.DEFEATED
	_defeat_blend = 0.0
	_defeat_center = Vector2(clampf(global_position.x, -7.0, 7.0), 4.6)
	for seg in _segments:
		var proxy: CableSegmentProxy = seg.get("proxy") as CableSegmentProxy
		if proxy != null and is_instance_valid(proxy):
			proxy.is_defeated = true
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
	defeated_signal.emit()


func _tick_defeat_coil(delta: float) -> void:
	_defeat_blend = minf(1.0, _defeat_blend + delta * 0.95)
	# 温和盘卷成检修电缆卷
	for i in range(_segments.size()):
		var t: float = float(i)
		var ang: float = t * 0.72 + _anim_time * 0.15
		var r: float = 1.05 + t * 0.28
		var target := Vector3(_defeat_center.x + cos(ang) * r, _defeat_center.y + sin(ang) * r * 0.55, 0.0)
		var cur: Vector3 = _segments[i]["pos"] as Vector3
		var blended: Vector3 = cur.lerp(target, minf(1.0, delta * 4.5))
		_segments[i]["pos"] = blended
		var node: Node3D = _segments[i]["node"] as Node3D
		if node != null and is_instance_valid(node):
			node.global_position = blended
			node.rotation = Vector3(0.0, 0.0, ang + PI * 0.5)
	if not _segments.is_empty():
		var head_p: Vector3 = _segments[0]["pos"] as Vector3
		global_position = Vector3(head_p.x, head_p.y, 0.0)


## ── 碰撞检测（尾部电插伤人 + B+RB 撞裂熔断扣）──
func _check_tail_contact_damage() -> void:
	if _player_ref == null or is_defeated or _tail_dmg_cd > 0.0 or stun_timer > 0.0:
		return
	if state == WormState.REDIRECT_FREEZE or state == WormState.REDIRECT_FLIGHT or state == WormState.PHASE_TRANSITION:
		return
	if _player_ref.current_state == EevoPlayer.MoveState.DASH or _player_ref.current_state == EevoPlayer.MoveState.IRON_JET:
		return
	var tail_p: Vector3 = get_tail_world_pos()
	var diff := Vector2(_player_ref.global_position.x - tail_p.x, _player_ref.global_position.y - tail_p.y)
	if diff.length() <= TAIL_HIT_RADIUS:
		_tail_dmg_cd = 0.75
		var knock_dir := Vector3(signf(diff.x) if absf(diff.x) > 0.05 else -1.0, 0.45, 0.0)
		_player_ref.take_damage(1, knock_dir, &"tail_plug")


func _check_player_jet_slam_on_fuses() -> void:
	if _player_ref == null or is_defeated or _seg_whip_cd > 0.0:
		return
	if _player_ref.current_state != EevoPlayer.MoveState.IRON_JET:
		return
	var p_pos := Vector2(_player_ref.global_position.x, _player_ref.global_position.y)
	for i in range(1, _segments.size() - 1):
		var seg: Dictionary = _segments[i]
		if not bool(seg["is_fuse"]):
			continue
		var sp3: Vector3 = seg["pos"] as Vector3
		if p_pos.distance_to(Vector2(sp3.x, sp3.y)) <= 1.55:
			_seg_whip_cd = 0.35
			if bool(seg["cracked"]):
				seg["cracked"] = false
				_segments[i] = seg
				_player_ref.gain_overcharge(1)
				_apply_hp_loss(JET_CRACKED_FUSE_DMG, &"jet_cracked_fuse")
				apply_stun(0.75)
				spark_burst_requested.emit(sp3, 18, Color(1.0, 0.72, 0.16))
				if audio_chime != null:
					audio_chime.play_iron_clang()
				camera_shake_requested.emit(0.32, 0.20)
				boss_feedback.emit("B+RB 铁球喷气轰爆裂扣！-%d HP · +1 爆槽！" % JET_CRACKED_FUSE_DMG, Color(1.0, 0.76, 0.22))
			else:
				seg["cracked"] = true
				_segments[i] = seg
				_apply_hp_loss(JET_UNCRACKED_FUSE_DMG, &"jet_uncracked_fuse")
				spark_burst_requested.emit(sp3, 12, Color(1.0, 0.78, 0.26))
				if audio_chime != null:
					audio_chime.play_iron_clang()
				camera_shake_requested.emit(0.22, 0.14)
				boss_feedback.emit("B+RB 撞裂琥珀扣！-%d HP（再撞爆它得 6 伤！）" % JET_UNCRACKED_FUSE_DMG, Color(1.0, 0.82, 0.30))
			return


## 游动期温和避让玩家，避免无预告“蛇头乱穿撞掉血”（真正攻击仍靠红激光重扑与尾插）
func _apply_gentle_player_avoidance(target: Vector2) -> Vector2:
	if _player_ref == null:
		return target
	var cur := Vector2(global_position.x, global_position.y)
	var p2 := Vector2(_player_ref.global_position.x, _player_ref.global_position.y)
	var away: Vector2 = cur - p2
	var dist: float = away.length()
	if dist < PLAYER_AVOID_RADIUS and dist > 0.05:
		var push_w: float = clampf((PLAYER_AVOID_RADIUS - dist) / PLAYER_AVOID_RADIUS, 0.0, 1.0)
		return target + away.normalized() * (4.6 * push_w)
	return target


## ── 轨迹与几何段体管理 ──
func _move_head_toward(target: Vector2, speed: float, delta: float) -> void:
	var cur := Vector2(global_position.x, global_position.y)
	var to_t: Vector2 = target - cur
	var desired_dir: Vector2 = to_t.normalized() if to_t.length_squared() > 0.04 else _heading
	var cur_ang: float = _heading.angle()
	var tgt_ang: float = desired_dir.angle()
	var turn_rate: float = 4.6 if phase == 1 else 5.4
	var next_ang: float = cur_ang + clampf(angle_difference(cur_ang, tgt_ang), -turn_rate * delta, turn_rate * delta)
	_heading = Vector2(cos(next_ang), sin(next_ang)).normalized()
	_set_head_pos(cur + _heading * speed * delta)


func _set_head_pos(pos2: Vector2) -> void:
	var clamped := Vector2(
		clampf(pos2.x, ARENA_MIN_X, ARENA_MAX_X),
		clampf(pos2.y, ARENA_MIN_Y, ARENA_MAX_Y)
	)
	global_position = Vector3(clamped.x, clamped.y, 0.0)
	var head3 := Vector3(clamped.x, clamped.y, 0.0)
	if _trail.is_empty():
		_trail.append(head3)
		return
	var dist: float = _trail[0].distance_to(head3)
	if dist >= TRAIL_STEP:
		_trail.insert(0, head3)
		while _trail.size() > MAX_TRAIL_POINTS:
			_trail.pop_back()


func _update_lunge_aim() -> void:
	var target: Vector2 = Vector2(_player_ref.global_position.x, _player_ref.global_position.y) if _player_ref != null else Vector2(-5.0, 2.0)
	var cur := Vector2(global_position.x, global_position.y)
	var d: Vector2 = target - cur
	if d.length_squared() > 0.04:
		_lunge_dir = d.normalized()


func _find_nearest_core() -> Node3D:
	if not _cores_provider.is_valid():
		return null
	var cores: Variant = _cores_provider.call()
	if not (cores is Array):
		return null
	var best: Node3D = null
	var best_d: float = INF
	var head2 := Vector2(global_position.x, global_position.y)
	for c in (cores as Array):
		if c is Node3D and is_instance_valid(c) and not (c as Node3D).is_queued_for_deletion():
			var c_node := c as Node3D
			var d: float = head2.distance_to(Vector2(c_node.global_position.x, c_node.global_position.y))
			if d < best_d:
				best_d = d
				best = c_node
	return best


func _init_coiled_trail_and_segments(count: int) -> void:
	seg_count = clampi(count, MIN_SEGMENTS, MAX_SEGMENTS)
	_trail.clear()
	# 初始铺设优雅的 U 弯蛇身轨迹（头朝左下方对着玩家，第 2/5 节琥珀扣清晰展开在玩家眼前！）
	var total_len: float = float(MAX_SEGMENTS + 4) * SEG_SPACING
	var steps: int = int(ceilf(total_len / TRAIL_STEP))
	for s in range(steps):
		var dist_along: float = float(s) * TRAIL_STEP
		var px: float = 0.0
		var py: float = 10.0
		if dist_along <= 5.5:
			px = -1.5 + dist_along
			py = 8.4 + sin(dist_along * 0.52) * 1.1
		else:
			var t: float = dist_along - 5.5
			var ang: float = -PI * 0.5 + t * 0.27
			px = 4.0 + cos(ang) * 4.2
			py = 13.0 + sin(ang) * 4.2
		_trail.append(Vector3(clampf(px, ARENA_MIN_X, ARENA_MAX_X), clampf(py, ARENA_MIN_Y, ARENA_MAX_Y), 0.0))
	global_position = _trail[0]
	_heading = Vector2(-1.0, 0.0)
	_rebuild_segments_keep_trail(seg_count)


func _rebuild_segments_keep_trail(new_count: int) -> void:
	seg_count = clampi(new_count, MIN_SEGMENTS, MAX_SEGMENTS)
	for seg in _segments:
		var n: Node = seg.get("node") as Node
		if n != null and is_instance_valid(n):
			n.queue_free()
		var pr: Node = seg.get("proxy") as Node
		if pr != null and is_instance_valid(pr):
			pr.queue_free()
	_segments.clear()

	for i in range(seg_count):
		var is_head: bool = i == 0
		var is_tail: bool = i == seg_count - 1
		var is_fuse: bool = (not is_head) and (not is_tail) and (i >= 2) and ((i - 2) % 3 == 0)
		var seg_node := Node3D.new()
		seg_node.name = "Seg_%d" % i
		var body_mat: StandardMaterial3D = null
		var core_mat: StandardMaterial3D = null
		var halo_ring: MeshInstance3D = null
		var halo_mat: StandardMaterial3D = null
		var proxy: CableSegmentProxy = null

		if is_head:
			# 头部视觉挂在 _head_root，无需额外网格
			pass
		elif is_tail:
			_populate_plug_tail_mesh(seg_node)
		elif is_fuse:
			var fuse_visuals: Dictionary = _populate_fuse_joint_mesh(seg_node)
			core_mat = fuse_visuals["core_mat"] as StandardMaterial3D
			halo_ring = fuse_visuals["halo_ring"] as MeshInstance3D
			halo_mat = fuse_visuals["halo_mat"] as StandardMaterial3D
			proxy = _create_segment_proxy(i, true)
		else:
			body_mat = _populate_conduit_mesh(seg_node)
			proxy = _create_segment_proxy(i, false)

		if _seg_container != null:
			_seg_container.add_child(seg_node)
		_segments.append({
			"idx": i,
			"is_fuse": is_fuse,
			"is_lit": false,
			"cracked": false,
			"node": seg_node,
			"proxy": proxy,
			"body_mat": body_mat,
			"core_mat": core_mat,
			"halo_ring": halo_ring,
			"halo_mat": halo_mat,
			"pos": _sample_trail_at_distance(float(i) * SEG_SPACING),
		})

	_refresh_lit_fuses()
	_update_segment_positions_from_trail()


func _create_segment_proxy(seg_idx: int, is_fuse: bool) -> CableSegmentProxy:
	var proxy := CableSegmentProxy.new()
	proxy.name = "SegProxy_%d" % seg_idx
	proxy.worm = self
	proxy.seg_index = seg_idx
	proxy.is_fuse = is_fuse
	proxy.add_to_group(&"enemies")
	if is_fuse:
		proxy.add_to_group(&"swallow_targets")
	if _seg_container != null:
		_seg_container.add_child(proxy)
	return proxy


func _refresh_lit_fuses() -> void:
	var target_lit: int = 2 if phase == 2 else 1
	var fuse_indices: Array[int] = []
	for i in range(_segments.size()):
		if bool(_segments[i]["is_fuse"]):
			fuse_indices.append(i)
	var lit_now: int = 0
	for k in range(fuse_indices.size()):
		var seg_i: int = fuse_indices[k]
		var should_light: bool = lit_now < target_lit
		var seg: Dictionary = _segments[seg_i]
		seg["is_lit"] = should_light
		_segments[seg_i] = seg
		if should_light:
			lit_now += 1
	lit_fuse_count = lit_now


func _sample_trail_at_distance(dist_target: float) -> Vector3:
	if _trail.is_empty():
		return global_position
	var accum: float = 0.0
	for i in range(_trail.size() - 1):
		var a: Vector3 = _trail[i]
		var b: Vector3 = _trail[i + 1]
		var seg_d: float = a.distance_to(b)
		if accum + seg_d >= dist_target and seg_d > 0.0001:
			var t: float = (dist_target - accum) / seg_d
			return a.lerp(b, t)
		accum += seg_d
	return _trail[_trail.size() - 1]


func _update_segment_positions_from_trail() -> void:
	if _segments.is_empty():
		return
	var head_p: Vector3 = Vector3(global_position.x, global_position.y, 0.0)
	for i in range(_segments.size()):
		var p: Vector3 = head_p if i == 0 else _sample_trail_at_distance(float(i) * SEG_SPACING)
		# 三层景深防“虫体乱穿难判断”：头/尾插 z=+0.10（危险前景），熔断扣 z=-0.04（弱点中景），哑黑安全壳 z=-0.22（可踩背景）
		var is_tail: bool = i == _segments.size() - 1
		var z_layer: float = 0.10 if (i == 0 or is_tail) else (-0.04 if bool(_segments[i]["is_fuse"]) else -0.22)
		p.z = z_layer
		var seg: Dictionary = _segments[i]
		seg["pos"] = p
		_segments[i] = seg
		var node: Node3D = seg.get("node") as Node3D
		if node != null and is_instance_valid(node):
			node.global_position = p
			if i > 0:
				var prev_p: Vector3 = _segments[i - 1]["pos"] as Vector3
				var dir: Vector2 = Vector2(prev_p.x - p.x, prev_p.y - p.y)
				if dir.length_squared() > 0.0001:
					node.rotation = Vector3(0.0, 0.0, atan2(dir.y, dir.x))
		var proxy: CableSegmentProxy = seg.get("proxy") as CableSegmentProxy
		if proxy != null and is_instance_valid(proxy):
			proxy.global_position = Vector3(p.x, p.y, 0.0)


func _is_parry_clear() -> void:
	is_parryable = false
	is_telegraphing = false
	attack_weight = &"light"


## ── 材质与工业造型构建 ──
func _init_shared_materials() -> void:
	# 拉开与冷蓝深色检修壁板的亮度对比，避免虫体融进背景
	_conduit_mat = StandardMaterial3D.new()
	_conduit_mat.albedo_color = Color(0.14, 0.16, 0.21)
	_conduit_mat.roughness = 0.80
	_conduit_mat.metallic = 0.28

	_conduit_rib_mat = StandardMaterial3D.new()
	_conduit_rib_mat.albedo_color = Color(0.26, 0.31, 0.38)
	_conduit_rib_mat.roughness = 0.65
	_conduit_rib_mat.metallic = 0.42

	# 顶部冷钢青安全踏板条：一眼看懂“哑黑壳可安全踩背弹跳！”
	_conduit_plate_mat = StandardMaterial3D.new()
	_conduit_plate_mat.albedo_color = Color(0.34, 0.78, 0.88)
	_conduit_plate_mat.emission_enabled = true
	_conduit_plate_mat.emission = Color(0.24, 0.68, 0.80)
	_conduit_plate_mat.emission_energy_multiplier = 0.55
	_conduit_plate_mat.roughness = 0.42

	_porcelain_mat = StandardMaterial3D.new()
	_porcelain_mat.albedo_color = Color(0.95, 0.93, 0.88)
	_porcelain_mat.roughness = 0.30

	_head_brass_mat = StandardMaterial3D.new()
	_head_brass_mat.albedo_color = Color(0.92, 0.70, 0.24)
	_head_brass_mat.metallic = 0.82
	_head_brass_mat.roughness = 0.26

	_head_eye_mat = StandardMaterial3D.new()
	_head_eye_mat.albedo_color = Color(1.0, 0.62, 0.16)
	_head_eye_mat.emission_enabled = true
	_head_eye_mat.emission = Color(1.0, 0.58, 0.14)
	_head_eye_mat.emission_energy_multiplier = 2.6

	_plug_mat = StandardMaterial3D.new()
	_plug_mat.albedo_color = Color(0.18, 0.20, 0.24)
	_plug_mat.roughness = 0.68

	_plug_prong_mat = StandardMaterial3D.new()
	_plug_prong_mat.albedo_color = Color(0.32, 0.94, 1.0)
	_plug_prong_mat.metallic = 0.85
	_plug_prong_mat.roughness = 0.22
	_plug_prong_mat.emission_enabled = true
	_plug_prong_mat.emission = Color(0.32, 0.94, 1.0)
	_plug_prong_mat.emission_energy_multiplier = 2.0


func _build_head_visuals() -> void:
	_head_root = Node3D.new()
	_head_root.name = "BrassWelderHead"
	add_child(_head_root)

	# 扁宽黄铜鳄鱼焊钳车头底盘
	var chassis := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.95, 1.38, 1.55)
	chassis.mesh = cm
	chassis.position = Vector3(-0.18, 0.0, 0.0)
	chassis.set_surface_override_material(0, _head_brass_mat)
	_head_root.add_child(chassis)

	# 上下双平行鳄鱼焊钳爪
	_jaw_upper = Node3D.new()
	_jaw_upper.position = Vector3(0.68, 0.36, 0.0)
	var ju_mesh := MeshInstance3D.new()
	var jum := BoxMesh.new()
	jum.size = Vector3(1.18, 0.32, 1.30)
	ju_mesh.mesh = jum
	ju_mesh.position = Vector3(0.54, 0.0, 0.0)
	ju_mesh.set_surface_override_material(0, _head_brass_mat)
	_jaw_upper.add_child(ju_mesh)
	_head_root.add_child(_jaw_upper)

	_jaw_lower = Node3D.new()
	_jaw_lower.position = Vector3(0.68, -0.36, 0.0)
	var jl_mesh := MeshInstance3D.new()
	jl_mesh.mesh = jum
	jl_mesh.position = Vector3(0.54, 0.0, 0.0)
	jl_mesh.set_surface_override_material(0, _head_brass_mat)
	_jaw_lower.add_child(jl_mesh)
	_head_root.add_child(_jaw_lower)

	# 焊钳探照灯/单眸
	var eye := MeshInstance3D.new()
	var em := CylinderMesh.new()
	em.top_radius = 0.24
	em.bottom_radius = 0.28
	em.height = 0.38
	eye.mesh = em
	eye.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	eye.position = Vector3(0.30, 0.14, 0.78)
	eye.set_surface_override_material(0, _head_eye_mat)
	_head_root.add_child(eye)

	# B+LB 闪白金弹反提示环
	_head_parry_mat = StandardMaterial3D.new()
	_head_parry_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_head_parry_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_head_parry_mat.albedo_color = Color(1.0, 0.92, 0.38, 0.92)
	_head_parry_ring = MeshInstance3D.new()
	var pr := TorusMesh.new()
	pr.inner_radius = 1.48
	pr.outer_radius = 1.72
	_head_parry_ring.mesh = pr
	_head_parry_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_head_parry_ring.set_surface_override_material(0, _head_parry_mat)
	_head_parry_ring.visible = false
	_head_root.add_child(_head_parry_ring)

	# 眩晕金星环
	_stun_stars = Node3D.new()
	_stun_stars.position = Vector3(0.0, 1.55, 0.0)
	_stun_stars.visible = false
	_head_root.add_child(_stun_stars)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.94, 0.34)
	var sb := BoxMesh.new()
	sb.size = Vector3(0.24, 0.24, 0.24)
	for i in range(4):
		var st := MeshInstance3D.new()
		st.mesh = sb
		st.set_surface_override_material(0, smat)
		var ang: float = TAU * float(i) / 4.0
		st.position = Vector3(cos(ang) * 0.92, 0.0, sin(ang) * 0.92)
		_stun_stars.add_child(st)


func _build_laser_and_redirect_vfx() -> void:
	# D-83 红激光直线焊钳重扑瞄准线
	_laser_sight_mat = StandardMaterial3D.new()
	_laser_sight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_sight_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_sight_mat.albedo_color = Color(1.0, 0.16, 0.12, 0.65)
	_laser_sight = MeshInstance3D.new()
	_laser_sight.top_level = true
	var lm := BoxMesh.new()
	lm.size = Vector3(1.0, 0.16, 0.12)
	_laser_sight.mesh = lm
	_laser_sight.set_surface_override_material(0, _laser_sight_mat)
	_laser_sight.visible = false
	add_child(_laser_sight)

	# B+LB 偏头真时停 ±120° 金色扇形瞄准弧 + 主箭头
	_redirect_arc_root = Node3D.new()
	_redirect_arc_root.name = "RedirectAimArc"
	_redirect_arc_root.top_level = true
	_redirect_arc_root.visible = false
	add_child(_redirect_arc_root)

	var arc_mat := StandardMaterial3D.new()
	arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arc_mat.albedo_color = Color(1.0, 0.86, 0.24, 0.42)
	var tick_m := BoxMesh.new()
	tick_m.size = Vector3(0.42, 0.10, 0.08)
	_redirect_arc_fan.clear()
	for i in range(13):
		var t: float = lerpf(-REDIRECT_MAX_ANGLE_RAD, REDIRECT_MAX_ANGLE_RAD, float(i) / 12.0)
		var seg := MeshInstance3D.new()
		seg.mesh = tick_m
		seg.position = Vector3(cos(t) * 3.8, sin(t) * 3.8, 0.4)
		seg.rotation = Vector3(0.0, 0.0, t)
		seg.set_surface_override_material(0, arc_mat)
		_redirect_arc_root.add_child(seg)
		_redirect_arc_fan.append(seg)

	_redirect_arrow_pivot = Node3D.new()
	_redirect_arc_root.add_child(_redirect_arrow_pivot)
	_redirect_arrow_mat = StandardMaterial3D.new()
	_redirect_arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_redirect_arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_redirect_arrow_mat.albedo_color = Color(1.0, 0.94, 0.34, 0.96)
	var shaft := MeshInstance3D.new()
	var shm := BoxMesh.new()
	shm.size = Vector3(3.6, 0.22, 0.12)
	shaft.mesh = shm
	shaft.position = Vector3(1.8, 0.0, 0.5)
	shaft.set_surface_override_material(0, _redirect_arrow_mat)
	_redirect_arrow_pivot.add_child(shaft)
	var tip := MeshInstance3D.new()
	var tpm := CylinderMesh.new()
	tpm.top_radius = 0.0
	tpm.bottom_radius = 0.44
	tpm.height = 0.85
	tip.mesh = tpm
	tip.rotation = Vector3(0.0, 0.0, -PI * 0.5)
	tip.position = Vector3(3.9, 0.0, 0.5)
	tip.set_surface_override_material(0, _redirect_arrow_mat)
	_redirect_arrow_pivot.add_child(tip)

	# 猎芯青色导向虚线（让玩家一眼看出缆蜈正在抢哪颗 ◆ 电容芯！）
	_hunt_line_mat = StandardMaterial3D.new()
	_hunt_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hunt_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hunt_line_mat.albedo_color = Color(0.28, 0.94, 1.0, 0.36)
	_hunt_line = MeshInstance3D.new()
	_hunt_line.top_level = true
	var hlm := BoxMesh.new()
	hlm.size = Vector3(1.0, 0.10, 0.06)
	_hunt_line.mesh = hlm
	_hunt_line.set_surface_override_material(0, _hunt_line_mat)
	_hunt_line.visible = false
	add_child(_hunt_line)

	# 自咬目标锁环（B+LB 真时停时直接套在即将咬中的琥珀扣上）
	_redirect_lock_mat = StandardMaterial3D.new()
	_redirect_lock_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_redirect_lock_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_redirect_lock_mat.albedo_color = Color(1.0, 0.96, 0.32, 0.95)
	_redirect_lock_ring = MeshInstance3D.new()
	_redirect_lock_ring.top_level = true
	var lr_m := TorusMesh.new()
	lr_m.inner_radius = 1.18
	lr_m.outer_radius = 1.44
	_redirect_lock_ring.mesh = lr_m
	_redirect_lock_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_redirect_lock_ring.set_surface_override_material(0, _redirect_lock_mat)
	_redirect_lock_ring.visible = false
	add_child(_redirect_lock_ring)

	_redirect_hint_label = Label3D.new()
	_redirect_hint_label.top_level = true
	_redirect_hint_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_redirect_hint_label.no_depth_test = true
	_redirect_hint_label.font_size = 28
	_redirect_hint_label.pixel_size = 0.011
	_redirect_hint_label.outline_size = 8
	_redirect_hint_label.outline_modulate = Color(0.04, 0.05, 0.08, 0.95)
	_redirect_hint_label.visible = false
	_redirect_arc_root.add_child(_redirect_hint_label)

	# 开场 1.9s 世界标签提示弱点扣（之后自动隐去不挡视线）
	_fuse_intro_label = Label3D.new()
	_fuse_intro_label.top_level = true
	_fuse_intro_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_fuse_intro_label.no_depth_test = true
	_fuse_intro_label.font_size = 26
	_fuse_intro_label.pixel_size = 0.010
	_fuse_intro_label.outline_size = 6
	_fuse_intro_label.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	_fuse_intro_label.modulate = Color(1.0, 0.86, 0.28)
	_fuse_intro_label.text = "弱点：劈这里！"
	_fuse_intro_label.visible = false
	add_child(_fuse_intro_label)


func _populate_conduit_mesh(parent_node: Node3D) -> StandardMaterial3D:
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.42, 1.18, 1.24)
	body.mesh = bm
	body.set_surface_override_material(0, _conduit_mat)
	parent_node.add_child(body)
	var rib_m := BoxMesh.new()
	rib_m.size = Vector3(0.18, 1.32, 1.34)
	for ox in [-0.36, 0.36]:
		var r := MeshInstance3D.new()
		r.mesh = rib_m
		r.position = Vector3(ox, 0.0, 0.0)
		r.set_surface_override_material(0, _conduit_rib_mat)
		parent_node.add_child(r)
	# 双侧冷青安全踏板标识条（无论蛇身朝左还是朝右翻都能一眼认出安全可踩背）
	var plate_m := BoxMesh.new()
	plate_m.size = Vector3(1.18, 0.10, 1.28)
	for oy in [-0.62, 0.62]:
		var plate := MeshInstance3D.new()
		plate.mesh = plate_m
		plate.position = Vector3(0.0, oy, 0.0)
		plate.set_surface_override_material(0, _conduit_plate_mat)
		parent_node.add_child(plate)
	return _conduit_mat


func _populate_fuse_joint_mesh(parent_node: Node3D) -> Dictionary:
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.68, 0.16)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.64, 0.12)
	core_mat.emission_energy_multiplier = 2.8

	# 大间距发光琥珀白瓷熔断扣 [▓]
	var core := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.16, 1.46, 1.36)
	core.mesh = cm
	core.set_surface_override_material(0, core_mat)
	parent_node.add_child(core)

	var cap_m := BoxMesh.new()
	cap_m.size = Vector3(0.32, 1.60, 1.48)
	for ox in [-0.62, 0.62]:
		var cap := MeshInstance3D.new()
		cap.mesh = cap_m
		cap.position = Vector3(ox, 0.0, 0.0)
		cap.set_surface_override_material(0, _porcelain_mat)
		parent_node.add_child(cap)

	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.albedo_color = Color(1.0, 0.78, 0.18, 0.72)
	var halo_ring := MeshInstance3D.new()
	var hm := TorusMesh.new()
	hm.inner_radius = 1.02
	hm.outer_radius = 1.20
	halo_ring.mesh = hm
	halo_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	halo_ring.set_surface_override_material(0, halo_mat)
	halo_ring.visible = false
	parent_node.add_child(halo_ring)

	return {"core_mat": core_mat, "halo_ring": halo_ring, "halo_mat": halo_mat}


func _populate_plug_tail_mesh(parent_node: Node3D) -> void:
	var housing := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(1.50, 1.36, 1.24)
	housing.mesh = hm
	housing.set_surface_override_material(0, _plug_mat)
	parent_node.add_child(housing)

	var collar := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.28, 1.50, 1.38)
	collar.mesh = cm
	collar.position = Vector3(0.58, 0.0, 0.0)
	collar.set_surface_override_material(0, _head_brass_mat)
	parent_node.add_child(collar)

	var prong_m := BoxMesh.new()
	prong_m.size = Vector3(0.95, 0.22, 0.26)
	for oy in [-0.34, 0.34]:
		var prong := MeshInstance3D.new()
		prong.mesh = prong_m
		prong.position = Vector3(-1.12, oy, 0.0)
		prong.set_surface_override_material(0, _plug_prong_mat)
		parent_node.add_child(prong)

	# 高压带电尾插警示圈（清晰区分“尾插带电伤人”与“中间黑背安全可踩”）
	_tail_warn_mat = StandardMaterial3D.new()
	_tail_warn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tail_warn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tail_warn_mat.albedo_color = Color(1.0, 0.34, 0.22, 0.62)
	_tail_warn_ring = MeshInstance3D.new()
	var wm := TorusMesh.new()
	wm.inner_radius = 0.92
	wm.outer_radius = 1.08
	_tail_warn_ring.mesh = wm
	_tail_warn_ring.position = Vector3(-0.65, 0.0, 0.08)
	_tail_warn_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_tail_warn_ring.set_surface_override_material(0, _tail_warn_mat)
	parent_node.add_child(_tail_warn_ring)


func _update_redirect_arc_visual() -> void:
	if _redirect_arc_root == null:
		return
	_redirect_arc_root.visible = redirect_freeze_active
	if not redirect_freeze_active:
		if _redirect_lock_ring != null:
			_redirect_lock_ring.visible = false
		if _redirect_hint_label != null:
			_redirect_hint_label.visible = false
		return
	_redirect_arc_root.global_position = Vector3(global_position.x, global_position.y, 0.25)
	_redirect_arc_root.rotation = Vector3(0.0, 0.0, redirect_base_dir.angle())
	var ratio: float = clampf(redirect_time_left / REDIRECT_FREEZE_DURATION, 0.0, 1.0)
	if _redirect_arrow_pivot != null:
		var rel_ang: float = redirect_base_dir.angle_to(redirect_aim_dir)
		_redirect_arrow_pivot.rotation = Vector3(0.0, 0.0, rel_ang)
		_redirect_arrow_pivot.scale = Vector3(lerpf(0.35, 1.0, ratio), 1.0, 1.0)
		if _redirect_arrow_mat != null:
			_redirect_arrow_mat.albedo_color = Color(1.0, 0.34, 0.14, 0.98).lerp(Color(1.0, 0.94, 0.32, 0.96), ratio)
	var has_lock: bool = redirect_locked_fuse_idx >= 0 and redirect_locked_fuse_idx < _segments.size()
	if _redirect_lock_ring != null:
		_redirect_lock_ring.visible = has_lock
		if has_lock:
			var lp: Vector3 = _segments[redirect_locked_fuse_idx]["pos"] as Vector3
			_redirect_lock_ring.global_position = Vector3(lp.x, lp.y, 0.35)
			var ls: float = 1.0 + 0.12 * sin(float(Time.get_ticks_msec()) * 0.025)
			_redirect_lock_ring.scale = Vector3(ls, ls, 1.0)
	if _redirect_hint_label != null:
		_redirect_hint_label.visible = true
		var hint_y: float = global_position.y - 2.35 if global_position.y > 19.6 else clampf(global_position.y + 2.35, 2.4, 21.6)
		_redirect_hint_label.global_position = Vector3(clampf(global_position.x, -10.5, 10.5), hint_y, 0.5)
		if has_lock:
			_redirect_hint_label.text = "✓ 锁定琥珀扣！松键甩头爆 12-16 伤"
			_redirect_hint_label.modulate = Color(1.0, 0.94, 0.30)
		else:
			_redirect_hint_label.text = "未瞄扣 · 撞墙保底 6 伤"
			_redirect_hint_label.modulate = Color(1.0, 0.62, 0.28)


func _update_visuals(delta: float) -> void:
	if _head_root != null:
		var wobble: float = sin(_anim_time * 34.0) * 0.14 if (stun_timer > 0.0 and not is_defeated) else 0.0
		_head_root.rotation = Vector3(0.0, 0.0, _heading.angle() + wobble)
	var jaw_open: float = 0.05 if is_defeated else (0.42 if (state == WormState.LUNGE_WINDUP or state == WormState.LUNGE_DASH) else (0.28 + 0.18 * sin(_anim_time * 38.0) if stun_timer > 0.0 else 0.12 + 0.05 * sin(_anim_time * 5.0)))
	if _jaw_upper != null and _jaw_lower != null:
		_jaw_upper.rotation.z = lerpf(_jaw_upper.rotation.z, jaw_open, minf(1.0, delta * 18.0))
		_jaw_lower.rotation.z = lerpf(_jaw_lower.rotation.z, -jaw_open, minf(1.0, delta * 18.0))

	if _head_eye_mat != null:
		if is_defeated:
			_head_eye_mat.albedo_color = Color(0.32, 0.96, 0.62)
			_head_eye_mat.emission = Color(0.30, 0.94, 0.58)
			_head_eye_mat.emission_energy_multiplier = 1.6
		elif state == WormState.LUNGE_WINDUP or state == WormState.LUNGE_DASH:
			_head_eye_mat.albedo_color = Color(1.0, 0.22, 0.14)
			_head_eye_mat.emission = Color(1.0, 0.16, 0.12)
			_head_eye_mat.emission_energy_multiplier = 4.0
		elif _hit_flash_timer > 0.0:
			_head_eye_mat.albedo_color = Color.WHITE
			_head_eye_mat.emission = Color.WHITE
			_head_eye_mat.emission_energy_multiplier = 4.5
		else:
			_head_eye_mat.albedo_color = Color(1.0, 0.62, 0.16)
			_head_eye_mat.emission = Color(1.0, 0.58, 0.14)
			_head_eye_mat.emission_energy_multiplier = 2.6

	if _head_parry_ring != null:
		var show_parry: bool = is_parryable and not is_defeated
		_head_parry_ring.visible = show_parry
		if show_parry:
			var ps: float = 1.0 + 0.18 * sin(_anim_time * 36.0)
			_head_parry_ring.scale = Vector3(ps, ps, 1.0)

	if _laser_sight != null:
		var show_laser: bool = state == WormState.LUNGE_WINDUP
		_laser_sight.visible = show_laser
		if show_laser:
			var beam_len: float = 24.0
			_laser_sight.global_position = Vector3(global_position.x, global_position.y, 0.15) + Vector3(_lunge_dir.x, _lunge_dir.y, 0.0) * (beam_len * 0.5)
			_laser_sight.rotation = Vector3(0.0, 0.0, _lunge_dir.angle())
			_laser_sight.scale = Vector3(beam_len, 1.6 if is_parryable else 0.9, 1.0)
			if _laser_sight_mat != null:
				_laser_sight_mat.albedo_color = Color(1.0, 0.94, 0.62, 0.85) if is_parryable else Color(1.0, 0.16, 0.12, 0.62)

	if _stun_stars != null:
		_stun_stars.visible = stun_timer > 0.0 and not is_defeated
		if _stun_stars.visible:
			_stun_stars.rotation.y += delta * 5.0

	# 猎芯青色导向虚线
	if _hunt_line != null:
		var hc: Node3D = get_hunted_core()
		var show_hunt: bool = (state == WormState.HUNT_CORE and hc != null and not is_defeated)
		_hunt_line.visible = show_hunt
		if show_hunt:
			var from_p := Vector2(global_position.x, global_position.y)
			var to_p := Vector2(hc.global_position.x, hc.global_position.y)
			var diff: Vector2 = to_p - from_p
			var dist: float = diff.length()
			if dist > 0.2:
				_hunt_line.global_position = Vector3((from_p.x + to_p.x) * 0.5, (from_p.y + to_p.y) * 0.5, -0.10)
				_hunt_line.rotation = Vector3(0.0, 0.0, diff.angle())
				_hunt_line.scale = Vector3(dist, 0.8 + 0.35 * sin(_anim_time * 12.0), 1.0)

	# 尾插带电预警环（蓄电吐弹前急闪亮青红）
	if _tail_warn_ring != null and _tail_warn_mat != null:
		_tail_warn_ring.visible = not is_defeated
		if _tail_charging:
			var cs: float = 1.15 + 0.28 * sin(_anim_time * 42.0)
			_tail_warn_ring.scale = Vector3(cs, cs, 1.0)
			_tail_warn_mat.albedo_color = Color(0.45, 0.98, 1.0, 0.94)
		elif stun_timer > 0.0:
			_tail_warn_ring.scale = Vector3.ONE
			_tail_warn_mat.albedo_color = Color(0.65, 0.72, 0.78, 0.22)
		else:
			var ws: float = 0.96 + 0.10 * sin(_anim_time * 10.0)
			_tail_warn_ring.scale = Vector3(ws, ws, 1.0)
			_tail_warn_mat.albedo_color = Color(1.0, 0.34, 0.22, 0.58)

	# 更新琥珀熔断扣亮度与外光环（点亮=炽琥珀脉冲；裂扣=红金闪烁；胜利=温润淡绿）
	var intro_fuse_pos: Vector3 = Vector3.ZERO
	var found_intro_fuse: bool = false
	for seg in _segments:
		var cmat: StandardMaterial3D = seg.get("core_mat") as StandardMaterial3D
		if cmat == null:
			continue
		var halo_ring: MeshInstance3D = seg.get("halo_ring") as MeshInstance3D
		var halo_mat: StandardMaterial3D = seg.get("halo_mat") as StandardMaterial3D
		var is_lit: bool = bool(seg["is_lit"])
		var is_cracked: bool = bool(seg["cracked"])
		var flare: float = 1.4 if _pillar_expose_timer > 0.0 else 1.0
		if is_defeated:
			cmat.albedo_color = Color(0.55, 0.88, 0.62)
			cmat.emission = Color(0.45, 0.85, 0.55)
			cmat.emission_energy_multiplier = 0.8
			if halo_ring != null:
				halo_ring.visible = false
		elif is_cracked:
			cmat.albedo_color = Color(1.0, 0.34, 0.14)
			cmat.emission = Color(1.0, 0.28, 0.10)
			cmat.emission_energy_multiplier = (4.2 + 0.8 * sin(_anim_time * 24.0)) * flare
			if halo_ring != null and halo_mat != null:
				halo_ring.visible = true
				halo_mat.albedo_color = Color(1.0, 0.30, 0.12, 0.88)
				var hs: float = 1.06 + 0.14 * sin(_anim_time * 26.0)
				halo_ring.scale = Vector3(hs, hs, 1.0)
		elif is_lit:
			cmat.albedo_color = Color(1.0, 0.72, 0.14)
			cmat.emission = Color(1.0, 0.66, 0.10)
			cmat.emission_energy_multiplier = (3.2 + 0.6 * sin(_anim_time * 12.0)) * flare
			if halo_ring != null and halo_mat != null:
				halo_ring.visible = true
				halo_mat.albedo_color = Color(1.0, 0.82, 0.20, 0.72)
				var hs2: float = 1.0 + 0.14 * sin(_anim_time * 12.0)
				halo_ring.scale = Vector3(hs2, hs2, 1.0)
			if not found_intro_fuse:
				found_intro_fuse = true
				intro_fuse_pos = seg["pos"] as Vector3
		else:
			cmat.albedo_color = Color(0.76, 0.50, 0.18)
			cmat.emission = Color(0.72, 0.44, 0.12)
			cmat.emission_energy_multiplier = 1.0 * flare
			if halo_ring != null:
				halo_ring.visible = _pillar_expose_timer > 0.0
				if _pillar_expose_timer > 0.0 and halo_mat != null:
					halo_mat.albedo_color = Color(1.0, 0.86, 0.24, 0.55)

	if _fuse_intro_label != null:
		var show_intro: bool = found_intro_fuse and not is_defeated and _intro_calm_timer > 0.0 and not redirect_freeze_active
		_fuse_intro_label.visible = show_intro
		if show_intro:
			_fuse_intro_label.global_position = Vector3(intro_fuse_pos.x, intro_fuse_pos.y + 1.85, 0.45)
