class_name BossRingCar
extends CharacterBody3D

## A3 Boss「司辰轮廊车（双环飞车 Boss · 96 HP = 48 + 48）」
## 独立工业机械人设（严禁继承 TestEnemy）：
## - 黄铜径向配重飞轮巡检车：瓷白整流罩 + 旋转重铜配重飞轮 + 侧向导向轮组 + 琥珀单眸 + 车尾亮琥珀充电导线
## - OPENING_DEMO（1.45s 无害开场示范）：亮起 6 点钟充电导线与无害预览脉波 + 切线红箭预告，玩家抢攻可直接切入实战
## - P1（hp > 48，硬锁 48 转阶段）：
##   1) RACING_OUTER：前 0.45s 铜轮巡航（非重击，可追斩 X/J 2HP）→ 随后切入红激光加速突进（D-83：唯一重威胁态，可 B+LB 埋伏截停！）
##   2) CHARGING_DOCK：停坞充能 2.15s，停稳即甩射 1~2 枚可吞铜火花镖（LB 吞镖反吐可熄灭坞并顺导线反噬 Boss 4 HP！）
##   3) INNER_DART_LOCK / RUSH / EXIT：红激光切入内环疾冲（顺手拨桥），结束经 0.42s 平滑导轨切回外环（绝不瞬移）
##   4) TOPPLED_STUN：遭 B+LB 迎面截停 / LT 锁轮磁爆 → 侧翻抖动冒火花 3.2s（X/J 每刀 3 HP！）
## - P2（hp <= 48，全舱刹停切 0.0g 保压）：
##   1) CROSS_CORE_LOCK：脱离轨道停外缘，0.62s 红激光追踪 + 0.30s 白金死锁（D-83 公平闪避/转桥窗）
##   2) CROSS_CORE_CHARGE：斜向穿心高速飞冲！可被 B+LB 截停（13 HP + 3.2s 晕），
##      或被玩家 Y 拨转的 55° 磁能钢桥「导磁制动抱死拦截」（12 HP + 3.2s 晕）！
##   3) FLING_DARTS：每 2 次穿芯后甩射可吞铜火花镖，维持吞镖交互
## - DEFEATED：温柔卸压滑至 6 点钟停靠，飞轮停转、琥珀单眸转翠绿安息

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal demo_pulse_requested(world_pos: Vector3)
signal dock_charge_started(dock_idx: int)
signal dock_charge_progress(dock_idx: int, ratio: float)
signal dock_charge_completed(dock_idx: int, world_pos: Vector3)
signal dock_charge_cancelled(dock_idx: int)
signal bridge_flick_requested(reason: StringName)
signal toppled_stun_started(duration: float, source: StringName)
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal defeated_signal

enum CarState {
	DORMANT,
	OPENING_DEMO,
	RACING_OUTER,
	CHARGING_DOCK,
	FLING_DARTS,
	INNER_DART_LOCK,
	INNER_DART_RUSH,
	INNER_DART_EXIT,
	CROSS_CORE_LOCK,
	CROSS_CORE_CHARGE,
	TOPPLED_STUN,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 96
const PHASE_2_THRESHOLD: int = 48

const OUTER_RAIL_RADIUS: float = 10.6
const INNER_RAIL_RADIUS: float = 6.8
const DOCK_ANGLES: Array[float] = [PI * 0.5, 0.0, -PI * 0.5, PI] # 12 / 3 / 6 / 9 点钟

# 伤害数值（对齐 A3 实战循环）
const WHIP_DAMAGE_NORMAL: int = 2
const WHIP_DAMAGE_TOPPLED: int = 3
const SWALLOW_SHOT_DAMAGE: int = 4
const DOCK_BACKFEED_DAMAGE: int = 4 # 吞镖熄灭发光充电坞时顺琥珀导线反噬 Boss
const LT_LOCK_DAMAGE: int = 4
const AMBUSH_INTERCEPT_DAMAGE: int = 13 # 12~14 HP 区间中值
const BRIDGE_BRAKE_BLOCK_DAMAGE: int = 12 # P2 钢桥导磁制动抱死
const TOPPLE_STUN_DURATION: float = 3.2
const SWALLOW_STAGGER_DURATION: float = 0.75
const DOCK_EXTINGUISH_STUN: float = 1.25

# 速度与节奏
const OPENING_DEMO_DURATION: float = 1.45
const OUTER_RACE_SPEED_RAD: float = 1.12
const OUTER_OVERDRIVE_SPEED_RAD: float = 1.56
const OUTER_CRUISE_DURATION: float = 0.45
const INNER_DART_SPEED_RAD: float = 2.65
const INNER_EXIT_DURATION: float = 0.42
const DOCK_CHARGE_DURATION: float = 2.15
const DOCK_FIRST_DART_DELAY: float = 0.30
const DOCK_SECOND_DART_DELAY: float = 1.15
const FLING_WINDUP_DURATION: float = 0.40
const INNER_LOCK_DURATION: float = 0.68
const CROSS_LOCK_DURATION: float = 0.92
const CROSS_LOCK_FREEZE_AT: float = 0.30 # 末段 0.30s 白金锁定方向，给高机动闪避与转桥留公平窗
const CROSS_CHARGE_SPEED: float = 19.2
const PHASE_TRANS_DURATION: float = 1.40
const DART_SPEED: float = 7.4

const HIT_HALF_EXTENTS := Vector2(1.25, 1.05)

var audio_chime: AudioChime = null

# 鸭子类型兼容字段（供 eevo_player.gd 读取，勿更名！）
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var phase: int = 1
var state: CarState = CarState.DORMANT
var stun_timer: float = 0.0
var is_defeated: bool = false
var is_telegraphing: bool = false
var is_parryable: bool = false
var is_flung: bool = false
var is_grabbed: bool = false
var attack_weight: StringName = &"light"

# 轨道与战斗状态（供 proto_boss_ringcar.gd 与冒烟测试读取）
var orbit_angle: float = -PI * 0.5 # 开局位于 6 点钟底部，方便玩家一眼看清与 ◉ 坞连线
var orbit_dir: float = 1.0 # +1 逆时针，-1 顺时针
var target_dock_idx: int = 1 # 默认朝 3 点钟坞加速
var active_charging_dock: int = -1
var dock_charge_timer: float = 0.0
var cross_charge_dir: Vector3 = Vector3.RIGHT
var cross_charge_start_pos: Vector3 = Vector3.ZERO
var cross_charge_target_pos: Vector3 = Vector3.ZERO
var docks_completed_count: int = 0
var docks_since_reverse: int = 0
var ambush_intercept_count: int = 0
var bridge_brake_block_count: int = 0
var lt_stall_count: int = 0
var swallow_hit_count: int = 0
var topple_slash_count: int = 0
var shockwave_hit_this_cast: bool = false
var outer_overdrive_active: bool = false
var cross_beam_locked: bool = false
var demo_pulse_count: int = 0
var dock_darts_fired_count: int = 0

var _player_ref: Node3D = null
var _state_timer: float = 0.0
var _demo_pulse_emitted: bool = false
var _outer_leg_elapsed: float = 0.0
var _dock_elapsed: float = 0.0
var _dock_darts_sent: int = 0
var _darts_left: int = 0
var _dart_cd: float = 0.0
var _hit_cooldown: float = 0.0
var _races_until_dart: int = 1
var _races_until_inner_dive: int = 2
var _inner_dive_traveled: float = 0.0
var _inner_exit_elapsed: float = 0.0
var _p2_charges_until_dart: int = 2
var _flywheel_spin: float = 0.0
var _flash_timer: float = 0.0
var _topple_wobble_time: float = 0.0
var _bridge_flick_done: bool = false
var _pre_topple_state: CarState = CarState.RACING_OUTER
var _topple_source: StringName = &""
var _charge_radius_crossed: bool = false
var _lt_lock_grace_timer: float = 0.0
var _base_laser_color := Color(1.0, 0.18, 0.16, 0.88)
var _locked_laser_color := Color(1.0, 0.92, 0.62, 0.96)
var _preview_guide_color := Color(0.38, 0.94, 1.0, 0.78)

# 视觉部件引用
var _visual_root: Node3D
var _body_pivot: Node3D
var _flywheel: Node3D
var _eye_mat: StandardMaterial3D
var _chassis_mat: StandardMaterial3D
var _thruster_mat: StandardMaterial3D
var _laser_line: MeshInstance3D
var _laser_mat: StandardMaterial3D
var _parry_flash_ring: MeshInstance3D
var _parry_ring_mat: StandardMaterial3D
var _charge_wire: MeshInstance3D
var _wire_mat: StandardMaterial3D
var _topple_halo: MeshInstance3D
var _base_chassis_color := Color(0.84, 0.64, 0.24)
var _base_eye_color := Color(1.0, 0.68, 0.16)


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	collision_layer = 0
	collision_mask = 0
	_build_visuals()
	_sync_orbit_position(OUTER_RAIL_RADIUS)
	_update_visuals(0.016)


func set_player_ref(player_node: Node3D) -> void:
	_player_ref = player_node


func wake_up() -> void:
	if is_defeated:
		return
	target_dock_idx = _pick_next_dock_idx()
	state = CarState.OPENING_DEMO
	_state_timer = OPENING_DEMO_DURATION
	_demo_pulse_emitted = false
	_outer_leg_elapsed = 0.0
	outer_overdrive_active = false
	cross_beam_locked = false
	_races_until_dart = 2
	_races_until_inner_dive = 2
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	_update_wire_visual()


func reset_boss() -> void:
	hp = MAX_HP
	phase = 1
	state = CarState.DORMANT
	stun_timer = 0.0
	is_defeated = false
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	is_grabbed = false
	attack_weight = &"light"
	orbit_angle = -PI * 0.5
	orbit_dir = 1.0
	target_dock_idx = 1
	active_charging_dock = -1
	dock_charge_timer = 0.0
	docks_completed_count = 0
	docks_since_reverse = 0
	ambush_intercept_count = 0
	bridge_brake_block_count = 0
	lt_stall_count = 0
	swallow_hit_count = 0
	topple_slash_count = 0
	shockwave_hit_this_cast = false
	outer_overdrive_active = false
	cross_beam_locked = false
	demo_pulse_count = 0
	dock_darts_fired_count = 0
	_state_timer = 0.0
	_demo_pulse_emitted = false
	_outer_leg_elapsed = 0.0
	_dock_elapsed = 0.0
	_dock_darts_sent = 0
	_darts_left = 0
	_dart_cd = 0.0
	_hit_cooldown = 0.0
	_races_until_dart = 2
	_races_until_inner_dive = 2
	_inner_dive_traveled = 0.0
	_inner_exit_elapsed = 0.0
	_p2_charges_until_dart = 2
	_flash_timer = 0.0
	_topple_wobble_time = 0.0
	_bridge_flick_done = false
	_topple_source = &""
	_charge_radius_crossed = false
	_lt_lock_grace_timer = 0.0
	if _chassis_mat != null:
		_chassis_mat.albedo_color = _base_chassis_color
		_chassis_mat.emission_enabled = false
	if _eye_mat != null:
		_eye_mat.albedo_color = _base_eye_color
		_eye_mat.emission = _base_eye_color
		_eye_mat.emission_energy_multiplier = 2.0
	if _thruster_mat != null:
		_thruster_mat.emission_energy_multiplier = 1.1
	if _body_pivot != null:
		_body_pivot.rotation = Vector3.ZERO
	_sync_orbit_position(OUTER_RAIL_RADIUS)
	_hide_telegraphs()
	_update_visuals(0.016)
	hp_changed.emit(hp, max_hp, phase)


func _physics_process(delta: float) -> void:
	if is_defeated:
		_tick_defeated(delta)
		_update_visuals(delta)
		return

	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_flash_timer = maxf(0.0, _flash_timer - delta)
	_lt_lock_grace_timer = maxf(0.0, _lt_lock_grace_timer - delta)

	match state:
		CarState.DORMANT:
			pass
		CarState.OPENING_DEMO:
			_tick_opening_demo(delta)
		CarState.RACING_OUTER:
			_tick_racing_outer(delta)
		CarState.CHARGING_DOCK:
			_tick_charging_dock(delta)
		CarState.FLING_DARTS:
			_tick_fling_darts(delta)
		CarState.INNER_DART_LOCK:
			_tick_inner_dart_lock(delta)
		CarState.INNER_DART_RUSH:
			_tick_inner_dart_rush(delta)
		CarState.INNER_DART_EXIT:
			_tick_inner_dart_exit(delta)
		CarState.CROSS_CORE_LOCK:
			_tick_cross_core_lock(delta)
		CarState.CROSS_CORE_CHARGE:
			_tick_cross_core_charge(delta)
		CarState.TOPPLED_STUN:
			_tick_toppled_stun(delta)
		CarState.PHASE_TRANSITION:
			_tick_phase_transition(delta)

	_update_visuals(delta)
	_update_wire_visual()


func _tick_opening_demo(delta: float) -> void:
	_state_timer -= delta
	_flywheel_spin += delta * 6.0 * orbit_dir
	is_telegraphing = false
	is_parryable = false
	outer_overdrive_active = false
	attack_weight = &"light"
	if not _demo_pulse_emitted and _state_timer <= OPENING_DEMO_DURATION - 0.35:
		_demo_pulse_emitted = true
		demo_pulse_count += 1
		demo_pulse_requested.emit(Vector3(cos(-PI * 0.5) * 11.4, sin(-PI * 0.5) * 11.4, 0.1))
		if audio_chime != null:
			audio_chime.play_flipper_snap()
	# D-83 合规：开场无害示范用青蓝导轨预告，绝不滥用红激光（红激光专指重威胁！）
	_show_tangent_laser(orbit_angle, OUTER_RAIL_RADIUS, orbit_dir, 6.2, false, true)
	if _state_timer <= 0.0:
		_hide_telegraphs()
		_enter_racing_outer()


func _enter_racing_outer() -> void:
	state = CarState.RACING_OUTER
	target_dock_idx = _pick_next_dock_idx()
	_outer_leg_elapsed = 0.0
	outer_overdrive_active = false
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	_hide_telegraphs()


func _tick_racing_outer(delta: float) -> void:
	_outer_leg_elapsed += delta
	var target_ang: float = DOCK_ANGLES[target_dock_idx]
	var ang_diff: float = _shortest_directed_angle_delta(orbit_angle, target_ang, orbit_dir)
	# D-83 合规：前 0.45s 为普通铜轮巡航（非重击），随后切入红激光加速段才标记 heavy 可被 B+LB 迎头截停！
	if _outer_leg_elapsed >= OUTER_CRUISE_DURATION and absf(ang_diff) > 0.22:
		if not outer_overdrive_active:
			outer_overdrive_active = true
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
		is_telegraphing = true
		is_parryable = true
		attack_weight = &"heavy"
		_show_tangent_laser(orbit_angle, OUTER_RAIL_RADIUS, orbit_dir, 6.8, true)
	else:
		outer_overdrive_active = false
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"
		_hide_telegraphs()

	var spd: float = OUTER_OVERDRIVE_SPEED_RAD if outer_overdrive_active else OUTER_RACE_SPEED_RAD
	var step: float = spd * delta
	_flywheel_spin += delta * (15.5 if outer_overdrive_active else 8.5) * orbit_dir
	if absf(ang_diff) <= step + 0.015:
		orbit_angle = target_ang
		outer_overdrive_active = false
		_hide_telegraphs()
		_sync_orbit_position(OUTER_RAIL_RADIUS)
		_begin_charging_dock(target_dock_idx)
	else:
		orbit_angle = wrapf(orbit_angle + orbit_dir * step, -PI, PI)
		_sync_orbit_position(OUTER_RAIL_RADIUS)


func _begin_charging_dock(dock_idx: int) -> void:
	active_charging_dock = dock_idx
	dock_charge_timer = DOCK_CHARGE_DURATION
	_dock_elapsed = 0.0
	_dock_darts_sent = 0
	outer_overdrive_active = false
	state = CarState.CHARGING_DOCK
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	_hide_telegraphs()
	dock_charge_started.emit(dock_idx)


func _tick_charging_dock(delta: float) -> void:
	_flywheel_spin += delta * 14.0 * orbit_dir
	_dock_elapsed += delta
	dock_charge_timer -= delta
	# 停坞立刻甩射可吞铜火花镖（第 1 枚 0.18s、第 2 枚 1.05s），消除干等冷场！
	if _dock_darts_sent == 0 and _dock_elapsed >= DOCK_FIRST_DART_DELAY:
		_dock_darts_sent = 1
		dock_darts_fired_count += 1
		_spawn_spark_dart()
	elif _dock_darts_sent == 1 and _dock_elapsed >= DOCK_SECOND_DART_DELAY:
		_dock_darts_sent = 2
		dock_darts_fired_count += 1
		_spawn_spark_dart()

	var ratio: float = clampf(1.0 - dock_charge_timer / DOCK_CHARGE_DURATION, 0.0, 1.0)
	if active_charging_dock >= 0:
		dock_charge_progress.emit(active_charging_dock, ratio)
	if dock_charge_timer <= 0.0:
		var finished_dock: int = active_charging_dock
		active_charging_dock = -1
		docks_completed_count += 1
		docks_since_reverse += 1
		dock_charge_completed.emit(finished_dock, global_position)
		if docks_since_reverse >= 3:
			docks_since_reverse = 0
			orbit_dir = -orbit_dir
			bridge_flick_requested.emit(&"reversing_pin")
			boss_feedback.emit("轮车撞击换向栓！反向加速并拨转内环 90°！", Color(1.0, 0.78, 0.28))
		_choose_next_p1_action()


func _choose_next_p1_action() -> void:
	_races_until_dart -= 1
	_races_until_inner_dive -= 1
	if _races_until_inner_dive <= 0:
		_races_until_inner_dive = 2
		_enter_inner_dart_lock()
		return
	if _races_until_dart <= 0:
		_races_until_dart = 2
		_enter_fling_darts(2)
		return
	_enter_racing_outer()


func _enter_fling_darts(count: int) -> void:
	state = CarState.FLING_DARTS
	_darts_left = count
	_dart_cd = FLING_WINDUP_DURATION
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"


func _tick_fling_darts(delta: float) -> void:
	_flywheel_spin += delta * 5.0
	_dart_cd -= delta
	if _dart_cd <= 0.0 and _darts_left > 0:
		_spawn_spark_dart()
		_darts_left -= 1
		_dart_cd = 0.42
	if _darts_left <= 0 and _dart_cd <= 0.0:
		if phase == 2:
			_enter_cross_core_lock()
		else:
			_enter_racing_outer()


func _enter_inner_dart_lock() -> void:
	state = CarState.INNER_DART_LOCK
	_state_timer = INNER_LOCK_DURATION
	_inner_dive_traveled = 0.0
	_bridge_flick_done = false
	outer_overdrive_active = false
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"heavy"
	# 切入内环时顺手拨转一次内环试图挡玩家抄近道
	bridge_flick_requested.emit(&"boss_flick")
	boss_feedback.emit("司辰轮廊车拨桥切入内环！迎头 B+LB 重钟截停！", Color(1.0, 0.48, 0.22))


func _tick_inner_dart_lock(delta: float) -> void:
	_state_timer -= delta
	_flywheel_spin += delta * 18.0 * orbit_dir
	# 逐渐从外环轨道收束到内环轨道（r=10.6 → 6.8）
	var t: float = clampf(1.0 - _state_timer / INNER_LOCK_DURATION, 0.0, 1.0)
	var rad: float = lerpf(OUTER_RAIL_RADIUS, INNER_RAIL_RADIUS, t)
	_sync_orbit_position(rad)
	_show_tangent_laser(orbit_angle, rad, orbit_dir, 7.5, false)
	if _state_timer <= 0.0:
		state = CarState.INNER_DART_RUSH
		is_telegraphing = true
		is_parryable = true
		attack_weight = &"heavy"


func _tick_inner_dart_rush(delta: float) -> void:
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"heavy"
	var step: float = INNER_DART_SPEED_RAD * delta
	orbit_angle = wrapf(orbit_angle + orbit_dir * step, -PI, PI)
	_inner_dive_traveled += step
	_flywheel_spin += delta * 24.0 * orbit_dir
	_sync_orbit_position(INNER_RAIL_RADIUS)
	_show_tangent_laser(orbit_angle, INNER_RAIL_RADIUS, orbit_dir, 7.5, false)
	if _inner_dive_traveled >= deg_to_rad(135.0):
		_hide_telegraphs()
		_enter_inner_dart_exit()


func _enter_inner_dart_exit() -> void:
	state = CarState.INNER_DART_EXIT
	_inner_exit_elapsed = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	_hide_telegraphs()


func _tick_inner_dart_exit(delta: float) -> void:
	_inner_exit_elapsed += delta
	var t: float = clampf(_inner_exit_elapsed / INNER_EXIT_DURATION, 0.0, 1.0)
	var smooth_t: float = t * t * (3.0 - 2.0 * t)
	orbit_angle = wrapf(orbit_angle + orbit_dir * 0.65 * delta, -PI, PI)
	_flywheel_spin += delta * 11.0 * orbit_dir
	_sync_orbit_position(lerpf(INNER_RAIL_RADIUS, OUTER_RAIL_RADIUS, smooth_t))
	if t >= 1.0:
		_sync_orbit_position(OUTER_RAIL_RADIUS)
		_enter_racing_outer()


func _enter_cross_core_lock() -> void:
	state = CarState.CROSS_CORE_LOCK
	_state_timer = CROSS_LOCK_DURATION
	_charge_radius_crossed = false
	cross_beam_locked = false
	outer_overdrive_active = false
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"heavy"
	# 将 Boss 稳定停留在外环边缘（r=9.8m）锁定玩家穿过 0.0g 核心井
	var cur_pos := Vector2(global_position.x, global_position.y)
	if cur_pos.length() < 4.0:
		cur_pos = Vector2(cos(orbit_angle), sin(orbit_angle)) * 9.8
	else:
		cur_pos = cur_pos.normalized() * 9.8
	global_position = Vector3(cur_pos.x, cur_pos.y, 0.0)
	orbit_angle = atan2(cur_pos.y, cur_pos.x)
	cross_charge_start_pos = global_position
	_update_cross_laser_aim()
	boss_feedback.emit("红激光跨芯锁定！[Y] 转钢桥拦路抱死（12伤）或 [B+LB] 截停（13伤）！", Color(1.0, 0.28, 0.22))


func _tick_cross_core_lock(delta: float) -> void:
	_state_timer -= delta
	_flywheel_spin += delta * 20.0
	if _state_timer > CROSS_LOCK_FREEZE_AT:
		cross_beam_locked = false
		_update_cross_laser_aim()
	else:
		if not cross_beam_locked:
			cross_beam_locked = true
			if audio_chime != null:
				audio_chime.play_flipper_snap()
		_show_line_laser(global_position, cross_charge_target_pos, 0.24, true)
	if _state_timer <= 0.0:
		state = CarState.CROSS_CORE_CHARGE
		_state_timer = 1.6
		cross_charge_start_pos = global_position
		_charge_radius_crossed = false
		if audio_chime != null:
			audio_chime.play_cannon_fire()


func _tick_cross_core_charge(delta: float) -> void:
	_state_timer -= delta
	_flywheel_spin += delta * 28.0
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"heavy"
	var prev_pos := Vector2(global_position.x, global_position.y)
	global_position += cross_charge_dir * CROSS_CHARGE_SPEED * delta
	global_position.z = 0.0
	var next_pos := Vector2(global_position.x, global_position.y)
	orbit_angle = atan2(next_pos.y, next_pos.x)
	_show_line_laser(global_position, global_position + cross_charge_dir * 8.0, 0.26, false)
	# 抵达对面外缘时收势并进入下一轮 P2 循环
	if next_pos.length() >= 9.9 and prev_pos.length() < next_pos.length() and _state_timer < 1.35:
		global_position = Vector3(next_pos.normalized().x * 9.8, next_pos.normalized().y * 9.8, 0.0)
		_hide_telegraphs()
		cross_beam_locked = false
		_p2_charges_until_dart -= 1
		if _p2_charges_until_dart <= 0:
			_p2_charges_until_dart = 2
			_enter_fling_darts(2)
		else:
			_enter_cross_core_lock()
		return
	if _state_timer <= 0.0:
		_hide_telegraphs()
		cross_beam_locked = false
		_enter_cross_core_lock()


func _tick_toppled_stun(delta: float) -> void:
	stun_timer = maxf(0.0, stun_timer - delta)
	_topple_wobble_time += delta
	_flywheel_spin = move_toward(_flywheel_spin, 0.0, delta * 18.0)
	is_telegraphing = false
	is_parryable = false
	outer_overdrive_active = false
	cross_beam_locked = false
	attack_weight = &"light"
	if stun_timer <= 0.0:
		if _body_pivot != null:
			_body_pivot.rotation.z = 0.0
		if phase == 2:
			_enter_cross_core_lock()
		else:
			_sync_orbit_position(OUTER_RAIL_RADIUS)
			_enter_racing_outer()


func _tick_phase_transition(delta: float) -> void:
	_state_timer -= delta
	_flywheel_spin = move_toward(_flywheel_spin, 0.0, delta * 12.0)
	is_telegraphing = false
	is_parryable = false
	if _state_timer <= 0.0:
		_enter_cross_core_lock()


func _tick_defeated(delta: float) -> void:
	var rest_pos := Vector3(0.0, -9.6, 0.0)
	global_position = global_position.move_toward(rest_pos, 5.5 * delta)
	global_position.z = 0.0
	_flywheel_spin = move_toward(_flywheel_spin, 0.0, delta * 8.0)
	if _body_pivot != null:
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, 0.0, delta * 4.0)


## ── 玩家与机关交互接口（鸭子类型对齐 eevo_player.gd） ──
func get_hit_center() -> Vector3:
	return global_position


func get_hit_half_extents() -> Vector2:
	return HIT_HALF_EXTENTS


func get_attack_weight() -> StringName:
	return attack_weight


func allows_safe_bounce() -> bool:
	return state == CarState.TOPPLED_STUN


func get_state_display_text() -> String:
	match state:
		CarState.DORMANT:
			return "待机"
		CarState.OPENING_DEMO:
			return "开场示范：亮线预示"
		CarState.RACING_OUTER:
			return "红激光加速（B+LB 迎头截停！）" if outer_overdrive_active else "外环巡航（可追斩 X/J）"
		CarState.CHARGING_DOCK:
			return "◉ 坞蓄能中（LB 吞镖灭坞！）"
		CarState.FLING_DARTS:
			return "甩射火花铜镖（LB 吞弹反吐）"
		CarState.INNER_DART_LOCK:
			return "切入内环锁轨"
		CarState.INNER_DART_RUSH:
			return "内环疾冲（B+LB 迎头截停！）"
		CarState.INNER_DART_EXIT:
			return "沿导轨切回外环"
		CarState.CROSS_CORE_LOCK:
			return "白金锁死！快转桥/闪避" if cross_beam_locked else "0.0g 跨芯红激光追踪"
		CarState.CROSS_CORE_CHARGE:
			return "0.0g 跨芯飞冲（钢桥/B+LB 拦截）"
		CarState.TOPPLED_STUN:
			return "侧翻硬直 %.1fs（X/J 连斩 3HP!）" % stun_timer
		CarState.PHASE_TRANSITION:
			return "全环刹停 · 切入 0.0g 保压"
		CarState.DEFEATED:
			return "✓ 温柔停靠休眠"
	return ""


## 受伤入口（兼容 4/5 参数调用，硬锁 48 HP 转 P2！）
func take_damage(amount: int, _hit_dir: Vector3 = Vector3.ZERO, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated or state == CarState.PHASE_TRANSITION:
		return false
	if not ignore_cooldown and _hit_cooldown > 0.0 and hit_source != &"whip":
		return false

	var final_dmg: int = amount
	if hit_source == &"swallow_shot":
		final_dmg = SWALLOW_SHOT_DAMAGE
		swallow_hit_count += 1
	elif hit_source == &"dock_backfeed":
		final_dmg = DOCK_BACKFEED_DAMAGE
		swallow_hit_count += 1
	elif hit_source == &"whip":
		if state == CarState.TOPPLED_STUN:
			final_dmg = WHIP_DAMAGE_TOPPLED
			topple_slash_count += 1
		else:
			final_dmg = WHIP_DAMAGE_NORMAL
	elif hit_source == &"ultimate_shockwave":
		if _lt_lock_grace_timer > 0.0:
			return false
		shockwave_hit_this_cast = true
		final_dmg = LT_LOCK_DAMAGE

	if not ignore_cooldown:
		_hit_cooldown = 0.08
	_flash_timer = 0.14

	# 玩家在开场示范期间抢先攻击时，顺滑跳过示范进入战斗（零强制播片锁操控）
	if state == CarState.OPENING_DEMO:
		_hide_telegraphs()
		_enter_racing_outer()

	var prev_hp: int = hp
	hp = maxi(0, hp - final_dmg)
	# P1 硬锁半血 48 HP 转阶段，确保玩家完整体验 P2 全环 0.0g 跨芯战斗！
	if phase == 1 and prev_hp > PHASE_2_THRESHOLD and hp <= PHASE_2_THRESHOLD:
		hp = PHASE_2_THRESHOLD
		hp_changed.emit(hp, max_hp, phase)
		_enter_phase_2()
		return true

	hp_changed.emit(hp, max_hp, phase)

	if hp <= 0:
		_enter_defeated()
		return true

	if hit_source == &"swallow_shot":
		if state == CarState.CHARGING_DOCK:
			cancel_active_dock_charge()
		boss_feedback.emit("吞镖反吐命中！-%d HP" % final_dmg, Color(0.45, 0.96, 1.0))
		if state != CarState.TOPPLED_STUN:
			apply_stun(SWALLOW_STAGGER_DURATION)
	elif cause_stun and hit_source == &"ultimate_shockwave":
		apply_topple_stun(TOPPLE_STUN_DURATION, &"lt_magnetic_lock")

	return true


## 轻弹反（LB）回调：不打大硬直但回蓝+1爆槽；重钟弹反（B+LB）触发 13 HP 迎头截停 + 3.2s 侧翻 + 拨桥！
func on_parried(_from_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if is_defeated:
		return
	if parry_tier == &"heavy":
		trigger_ambush_intercept(&"heavy_parry")
	else:
		# 轻弹反短暂打断冲势但不抢 B+LB 招牌高光
		if state == CarState.INNER_DART_RUSH or state == CarState.CROSS_CORE_CHARGE:
			_hide_telegraphs()
			apply_stun(1.0)
			boss_feedback.emit("轻弹反滑开！想打爆伤请用 [B+LB] 迎头截停！", Color(1.0, 0.86, 0.34))


func on_heavy_parried(_from_pos: Vector3, _aim_dir: Vector3) -> void:
	if is_defeated:
		return
	trigger_ambush_intercept(&"heavy_parry")


## 招牌大惩戒：B+LB 迎面埋伏截停（13 HP + 3.2s 侧翻硬直 + 触发内环转 90°！）
func trigger_ambush_intercept(source: StringName = &"heavy_parry") -> void:
	if is_defeated or state == CarState.PHASE_TRANSITION:
		return
	ambush_intercept_count += 1
	_cancel_dock_silently()
	_hide_telegraphs()
	hitstop_requested.emit(0.085)
	camera_shake_requested.emit(0.45, 0.30)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	take_damage(AMBUSH_INTERCEPT_DAMAGE, Vector3.ZERO, false, true, source)
	if not is_defeated and state != CarState.PHASE_TRANSITION:
		apply_topple_stun(TOPPLE_STUN_DURATION, source)
		bridge_flick_requested.emit(&"intercept_rotate")
		boss_feedback.emit("★ 埋伏截停！-%d HP + 侧翻 3.2s（快用 X/J 连斩！）" % AMBUSH_INTERCEPT_DAMAGE, Color(1.0, 0.90, 0.28))


## P2 专用：钢桥作为「导磁制动护盾」拦截斜向飞冲 Boss（12 HP + 3.2s 电磁抱死硬直，绝无“脱轨飞车”！）
func trigger_bridge_brake_block() -> void:
	if is_defeated or state == CarState.PHASE_TRANSITION:
		return
	bridge_brake_block_count += 1
	_hide_telegraphs()
	hitstop_requested.emit(0.08)
	camera_shake_requested.emit(0.42, 0.28)
	if audio_chime != null:
		audio_chime.play_iron_clang()
		audio_chime.play_heavy_clash_boom()
	take_damage(BRIDGE_BRAKE_BLOCK_DAMAGE, Vector3.ZERO, false, true, &"bridge_brake")
	if not is_defeated and state != CarState.PHASE_TRANSITION:
		apply_topple_stun(TOPPLE_STUN_DURATION, &"bridge_brake")
		bridge_flick_requested.emit(&"intercept_rotate")
		boss_feedback.emit("导磁制动拦截！钢桥抱死轮车 -%d HP + 硬直 3.2s！" % BRIDGE_BRAKE_BLOCK_DAMAGE, Color(0.42, 0.96, 1.0))


## LT「锁轮磁爆」原地刹翻并停住飞车（3.2s 硬直；同帧未被震波伤到则补 4 HP）
func apply_magnetic_wheel_lock() -> void:
	if is_defeated or state == CarState.PHASE_TRANSITION:
		shockwave_hit_this_cast = false
		return
	lt_stall_count += 1
	_cancel_dock_silently()
	_hide_telegraphs()
	var skip_dmg: bool = shockwave_hit_this_cast
	shockwave_hit_this_cast = false
	if not skip_dmg:
		_lt_lock_grace_timer = 0.15
		take_damage(LT_LOCK_DAMAGE, Vector3.ZERO, false, true, &"lt_magnetic_lock")
	if not is_defeated and state != CarState.PHASE_TRANSITION:
		apply_topple_stun(TOPPLE_STUN_DURATION, &"lt_magnetic_lock")
		boss_feedback.emit("LT 锁轮磁爆！原地刹停 3.2s & 内环 [Y] 冷却清零！", Color(1.0, 0.88, 0.30))


## 被吞镖反吐熄灭正在充能的 ◉ 坞（顺琥珀导线反噬 Boss 4 HP 并震晕 1.25s！）
func cancel_active_dock_charge(apply_backfeed: bool = false) -> bool:
	if active_charging_dock < 0:
		return false
	var cancelled_dock: int = active_charging_dock
	active_charging_dock = -1
	dock_charge_timer = 0.0
	dock_charge_cancelled.emit(cancelled_dock)
	if apply_backfeed and not is_defeated and state != CarState.PHASE_TRANSITION:
		take_damage(DOCK_BACKFEED_DAMAGE, Vector3.ZERO, false, true, &"dock_backfeed")
	if not is_defeated and state != CarState.PHASE_TRANSITION and state == CarState.CHARGING_DOCK:
		apply_stun(DOCK_EXTINGUISH_STUN if apply_backfeed else 0.95)
	return true


func apply_stun(duration: float, _knock_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated or state == CarState.PHASE_TRANSITION:
		return
	apply_topple_stun(maxf(stun_timer, duration), &"stun")


func apply_topple_stun(duration: float, source: StringName = &"topple") -> void:
	if is_defeated or state == CarState.PHASE_TRANSITION:
		return
	_pre_topple_state = state
	_topple_source = source
	state = CarState.TOPPLED_STUN
	stun_timer = duration
	_topple_wobble_time = 0.0
	is_telegraphing = false
	is_parryable = false
	outer_overdrive_active = false
	cross_beam_locked = false
	attack_weight = &"light"
	_hide_telegraphs()
	toppled_stun_started.emit(duration, source)


func _cancel_dock_silently() -> void:
	if active_charging_dock >= 0:
		var old_dock: int = active_charging_dock
		active_charging_dock = -1
		dock_charge_timer = 0.0
		dock_charge_cancelled.emit(old_dock)


func _enter_phase_2() -> void:
	phase = 2
	_cancel_dock_silently()
	_hide_telegraphs()
	state = CarState.PHASE_TRANSITION
	_state_timer = PHASE_TRANS_DURATION
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	attack_weight = &"light"
	_p2_charges_until_dart = 2
	if audio_chime != null:
		audio_chime.play_iron_clang()
		audio_chime.play_brass_band_snap()
	camera_shake_requested.emit(0.42, 0.45)
	phase_changed.emit(2)
	boss_feedback.emit("P2 全环刹停 → 0.0g 失重保压！内环钢桥转为导磁制动盾！", Color(0.42, 0.96, 1.0))


func _enter_defeated() -> void:
	is_defeated = true
	state = CarState.DEFEATED
	_cancel_dock_silently()
	_hide_telegraphs()
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	if _eye_mat != null:
		_eye_mat.albedo_color = Color(0.32, 0.96, 0.62)
		_eye_mat.emission = Color(0.32, 0.96, 0.62)
		_eye_mat.emission_energy_multiplier = 1.8
	if _thruster_mat != null:
		_thruster_mat.emission_energy_multiplier = 0.15
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
	defeated_signal.emit()


func _spawn_spark_dart() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var target_pos: Vector3 = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else Vector3.ZERO
	var dir := target_pos - global_position
	dir.z = 0.0
	# 贴身停坞时微朝 0.0g 中心井发射，防帧 1 背后生成直接擦伤玩家，也更便于玩家退半步吞镖
	if dir.length() < 2.2:
		var inward := -Vector3(global_position.x, global_position.y, 0.0)
		dir = inward if inward.length_squared() > 0.01 else Vector3.UP
	elif dir.length_squared() < 0.01:
		dir = Vector3.LEFT
	dir = dir.normalized()

	var dart := EnemyProjectile.new()
	dart.name = "SparkCopperDart"
	dart.can_swallow = true
	dart.owner_enemy = self
	dart.velocity = dir * DART_SPEED
	dart.damage = 1

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.34
	col.shape = sph
	dart.add_child(col)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "OrbMesh"
	var sphere := SphereMesh.new()
	sphere.radius = 0.30
	sphere.height = 0.60
	mesh_inst.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.72, 0.24)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.56, 0.16)
	mat.emission_energy_multiplier = 2.6
	mesh_inst.set_surface_override_material(0, mat)
	dart.add_child(mesh_inst)

	parent_node.add_child(dart)
	dart.global_position = global_position + dir * 1.15
	dart.global_position.z = 0.0


func _pick_next_dock_idx() -> int:
	var best_idx: int = 0
	var best_delta: float = TAU
	for i in range(DOCK_ANGLES.size()):
		var d: float = absf(_shortest_directed_angle_delta(orbit_angle, DOCK_ANGLES[i], orbit_dir))
		if d > 0.25 and d < best_delta:
			best_delta = d
			best_idx = i
	return best_idx


func _shortest_directed_angle_delta(from_ang: float, to_ang: float, dir_sign: float) -> float:
	var diff: float = wrapf(to_ang - from_ang, -PI, PI)
	if dir_sign >= 0.0:
		if diff < 0.0:
			diff += TAU
		return diff
	else:
		if diff > 0.0:
			diff -= TAU
		return diff


func _sync_orbit_position(radius: float) -> void:
	global_position = Vector3(cos(orbit_angle) * radius, sin(orbit_angle) * radius, 0.0)


func _update_cross_laser_aim() -> void:
	var target_pos: Vector3 = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else Vector3.ZERO
	var dir := target_pos - global_position
	dir.z = 0.0
	if dir.length_squared() < 0.04:
		dir = -Vector3(global_position.x, global_position.y, 0.0)
	if dir.length_squared() < 0.04:
		dir = Vector3.RIGHT
	cross_charge_dir = dir.normalized()
	cross_charge_target_pos = global_position + cross_charge_dir * 20.0
	_show_line_laser(global_position, cross_charge_target_pos, 0.16, false)


func _show_tangent_laser(angle: float, radius: float, dir_sign: float, laser_len: float = 7.5, highlight: bool = false, is_preview: bool = false) -> void:
	var tang := Vector3(-sin(angle) * dir_sign, cos(angle) * dir_sign, 0.0).normalized()
	var start_p := Vector3(cos(angle) * radius, sin(angle) * radius, 0.0)
	_show_line_laser(start_p, start_p + tang * laser_len, 0.15 if highlight else 0.13, highlight, is_preview)


func _show_line_laser(start_p: Vector3, end_p: Vector3, width: float, locked_flash: bool = false, is_preview: bool = false) -> void:
	if _laser_line == null:
		return
	var diff := end_p - start_p
	diff.z = 0.0
	var length: float = maxf(0.1, diff.length())
	_laser_line.visible = true
	_laser_line.global_position = (start_p + end_p) * 0.5 + Vector3(0.0, 0.0, 0.35)
	_laser_line.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))
	_laser_line.scale = Vector3(length, width, 1.0)
	if _laser_mat != null:
		if is_preview:
			_laser_mat.albedo_color = _preview_guide_color
		else:
			var pulse_on: bool = locked_flash and (int(Time.get_ticks_msec() / 55) % 2 == 0)
			_laser_mat.albedo_color = _locked_laser_color if pulse_on else _base_laser_color
	if _parry_flash_ring != null:
		_parry_flash_ring.visible = is_parryable
		var pulse: float = 1.0 + 0.16 * sin(Time.get_ticks_msec() * 0.025)
		_parry_flash_ring.scale = Vector3(pulse, pulse, 1.0)


func _hide_telegraphs() -> void:
	if _laser_line != null:
		_laser_line.visible = false
	if _parry_flash_ring != null:
		_parry_flash_ring.visible = false


func _update_wire_visual() -> void:
	if _charge_wire == null:
		return
	var show_wire: bool = (phase == 1 and not is_defeated and (state == CarState.RACING_OUTER or state == CarState.CHARGING_DOCK))
	_charge_wire.visible = show_wire
	if not show_wire:
		return
	var dock_idx: int = active_charging_dock if active_charging_dock >= 0 else target_dock_idx
	var ang: float = DOCK_ANGLES[clampi(dock_idx, 0, DOCK_ANGLES.size() - 1)]
	var dock_p := Vector3(cos(ang) * 11.4, sin(ang) * 11.4, 0.15)
	var diff := dock_p - global_position
	diff.z = 0.0
	var length: float = maxf(0.1, diff.length())
	_charge_wire.global_position = (global_position + dock_p) * 0.5 + Vector3(0.0, 0.0, 0.18)
	_charge_wire.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))
	var thick: float = 0.24 if state == CarState.CHARGING_DOCK else 0.10
	_charge_wire.scale = Vector3(length, thick, 1.0)
	if _wire_mat != null:
		_wire_mat.emission_energy_multiplier = 3.2 if state == CarState.CHARGING_DOCK else 1.5


func _update_visuals(delta: float) -> void:
	if _flywheel != null:
		_flywheel.rotation.z = _flywheel_spin
	if _topple_halo != null:
		_topple_halo.visible = (state == CarState.TOPPLED_STUN)
		if _topple_halo.visible:
			_topple_halo.rotation.z += delta * 6.0
	if _body_pivot != null:
		if state == CarState.TOPPLED_STUN:
			var rattle: float = sin(_topple_wobble_time * 34.0) * deg_to_rad(5.5)
			_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, deg_to_rad(52.0), delta * 14.0) + rattle
		elif state == CarState.CROSS_CORE_CHARGE or state == CarState.CROSS_CORE_LOCK:
			_body_pivot.rotation.z = atan2(cross_charge_dir.y, cross_charge_dir.x)
		elif not is_defeated:
			var tang_ang: float = orbit_angle + (PI * 0.5 if orbit_dir >= 0.0 else -PI * 0.5)
			_body_pivot.rotation.z = tang_ang
	if _thruster_mat != null and not is_defeated:
		var hot: bool = outer_overdrive_active or state == CarState.INNER_DART_RUSH or state == CarState.CROSS_CORE_CHARGE
		_thruster_mat.emission = Color(1.0, 0.52, 0.18) if hot else Color(0.24, 0.86, 1.0)
		_thruster_mat.albedo_color = Color(1.0, 0.64, 0.24) if hot else Color(0.28, 0.88, 1.0)
		_thruster_mat.emission_energy_multiplier = 3.0 if hot else 1.15
	if _chassis_mat != null:
		if _flash_timer > 0.0:
			_chassis_mat.albedo_color = Color(1.0, 0.96, 0.85)
			_chassis_mat.emission_enabled = true
			_chassis_mat.emission = Color(1.0, 0.88, 0.55)
			_chassis_mat.emission_energy_multiplier = 1.6
		else:
			_chassis_mat.albedo_color = _base_chassis_color
			_chassis_mat.emission_enabled = false


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_visual_root.add_child(_body_pivot)

	# 1. 黄铜巡检车身主体
	_chassis_mat = StandardMaterial3D.new()
	_chassis_mat.albedo_color = _base_chassis_color
	_chassis_mat.metallic = 0.82
	_chassis_mat.roughness = 0.28

	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(2.2, 0.95, 1.05)
	body.mesh = body_mesh
	body.set_surface_override_material(0, _chassis_mat)
	_body_pivot.add_child(body)

	# 2. 瓷白流线整流罩
	var cowl_mat := StandardMaterial3D.new()
	cowl_mat.albedo_color = Color(0.94, 0.96, 0.98)
	cowl_mat.roughness = 0.32
	var cowl := MeshInstance3D.new()
	var cowl_mesh := CylinderMesh.new()
	cowl_mesh.top_radius = 0.38
	cowl_mesh.bottom_radius = 0.52
	cowl_mesh.height = 1.15
	cowl.mesh = cowl_mesh
	cowl.rotation.z = -PI * 0.5
	cowl.position = Vector3(0.75, 0.08, 0.0)
	cowl.set_surface_override_material(0, cowl_mat)
	_body_pivot.add_child(cowl)

	# 3. 旋转配重飞轮 + 四辐条
	_flywheel = Node3D.new()
	_flywheel.name = "CounterweightFlywheel"
	_flywheel.position = Vector3(-0.22, 0.0, 0.58)
	_body_pivot.add_child(_flywheel)

	var dark_brass := StandardMaterial3D.new()
	dark_brass.albedo_color = Color(0.32, 0.25, 0.16)
	dark_brass.metallic = 0.86
	dark_brass.roughness = 0.30

	var rim := MeshInstance3D.new()
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 0.48
	rim_mesh.outer_radius = 0.68
	rim_mesh.rings = 24
	rim_mesh.ring_segments = 10
	rim.mesh = rim_mesh
	rim.rotation.x = PI * 0.5
	rim.set_surface_override_material(0, dark_brass)
	_flywheel.add_child(rim)

	for i in range(4):
		var spoke := MeshInstance3D.new()
		var s_mesh := BoxMesh.new()
		s_mesh.size = Vector3(1.12, 0.12, 0.12)
		spoke.mesh = s_mesh
		spoke.rotation.z = float(i) * PI * 0.25
		spoke.set_surface_override_material(0, _chassis_mat)
		_flywheel.add_child(spoke)

	# 4. 琥珀单眸（胜利后转翠绿！）
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = _base_eye_color
	_eye_mat.emission_enabled = true
	_eye_mat.emission = _base_eye_color
	_eye_mat.emission_energy_multiplier = 2.0
	var eye := MeshInstance3D.new()
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.20
	eye_mesh.height = 0.40
	eye.mesh = eye_mesh
	eye.position = Vector3(1.08, 0.08, 0.38)
	eye.set_surface_override_material(0, _eye_mat)
	_body_pivot.add_child(eye)

	# 5. 推进尾焰喷口 + 侧向双黄铜导向轮组（强化轨道巡检车人设）
	_thruster_mat = StandardMaterial3D.new()
	_thruster_mat.albedo_color = Color(0.28, 0.88, 1.0)
	_thruster_mat.emission_enabled = true
	_thruster_mat.emission = Color(0.24, 0.86, 1.0)
	_thruster_mat.emission_energy_multiplier = 1.1
	var thruster := MeshInstance3D.new()
	var t_mesh := CylinderMesh.new()
	t_mesh.top_radius = 0.14
	t_mesh.bottom_radius = 0.34
	t_mesh.height = 0.65
	thruster.mesh = t_mesh
	thruster.rotation.z = PI * 0.5
	thruster.position = Vector3(-1.35, 0.0, 0.0)
	thruster.set_surface_override_material(0, _thruster_mat)
	_body_pivot.add_child(thruster)

	var wheel_mat := StandardMaterial3D.new()
	wheel_mat.albedo_color = Color(0.58, 0.44, 0.20)
	wheel_mat.metallic = 0.85
	wheel_mat.roughness = 0.28
	for wx in [-0.72, 0.56]:
		var wheel := MeshInstance3D.new()
		var w_mesh := CylinderMesh.new()
		w_mesh.top_radius = 0.28
		w_mesh.bottom_radius = 0.28
		w_mesh.height = 0.32
		wheel.mesh = w_mesh
		wheel.rotation.x = PI * 0.5
		wheel.position = Vector3(wx, -0.52, 0.48)
		wheel.set_surface_override_material(0, wheel_mat)
		_body_pivot.add_child(wheel)

	# 6. 侧翻硬直金光晕圈
	_topple_halo = MeshInstance3D.new()
	var h_mesh := TorusMesh.new()
	h_mesh.inner_radius = 1.32
	h_mesh.outer_radius = 1.46
	h_mesh.rings = 28
	h_mesh.ring_segments = 8
	_topple_halo.mesh = h_mesh
	_topple_halo.rotation.x = PI * 0.5
	var h_mat := StandardMaterial3D.new()
	h_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	h_mat.albedo_color = Color(1.0, 0.90, 0.28, 0.88)
	h_mat.emission_enabled = true
	h_mat.emission = Color(1.0, 0.84, 0.24)
	h_mat.emission_energy_multiplier = 2.6
	_topple_halo.set_surface_override_material(0, h_mat)
	_topple_halo.visible = false
	_visual_root.add_child(_topple_halo)

	# 7. 白金截停提示环（is_parryable 期间闪烁）
	_parry_flash_ring = MeshInstance3D.new()
	var pr_mesh := TorusMesh.new()
	pr_mesh.inner_radius = 1.48
	pr_mesh.outer_radius = 1.62
	pr_mesh.rings = 28
	pr_mesh.ring_segments = 8
	_parry_flash_ring.mesh = pr_mesh
	_parry_flash_ring.rotation.x = PI * 0.5
	_parry_ring_mat = StandardMaterial3D.new()
	_parry_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_parry_ring_mat.albedo_color = Color(1.0, 0.94, 0.62, 0.80)
	_parry_ring_mat.emission_enabled = true
	_parry_ring_mat.emission = Color(1.0, 0.82, 0.28)
	_parry_ring_mat.emission_energy_multiplier = 2.2
	_parry_flash_ring.set_surface_override_material(0, _parry_ring_mat)
	_parry_flash_ring.visible = false
	_visual_root.add_child(_parry_flash_ring)

	# 8. 红激光锁定线（top_level 世界空间拉伸，D-83 统一重威胁视觉！）
	_laser_line = MeshInstance3D.new()
	_laser_line.name = "RedLaserLock"
	_laser_line.top_level = true
	var l_box := BoxMesh.new()
	l_box.size = Vector3(1.0, 1.0, 0.08)
	_laser_line.mesh = l_box
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.albedo_color = Color(1.0, 0.18, 0.16, 0.86)
	_laser_line.set_surface_override_material(0, _laser_mat)
	_laser_line.visible = false
	add_child(_laser_line)

	# 9. 车尾亮琥珀充电导线（top_level 世界空间连接下一座 ◉ 坞！）
	_charge_wire = MeshInstance3D.new()
	_charge_wire.name = "AmberChargeWire"
	_charge_wire.top_level = true
	var w_box := BoxMesh.new()
	w_box.size = Vector3(1.0, 1.0, 0.06)
	_charge_wire.mesh = w_box
	_wire_mat = StandardMaterial3D.new()
	_wire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wire_mat.albedo_color = Color(1.0, 0.72, 0.18, 0.90)
	_wire_mat.emission_enabled = true
	_wire_mat.emission = Color(1.0, 0.62, 0.12)
	_wire_mat.emission_energy_multiplier = 1.6
	_charge_wire.set_surface_override_material(0, _wire_mat)
	_charge_wire.visible = false
	add_child(_charge_wire)
