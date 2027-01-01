class_name PinballRailCannon
extends Node3D

## 可复用「弹球长轨道 → 高空瞄准发射炮筒」模块化组件
## 状态机（扁平清晰 5 状态）：READY → ROLLING → AIM_FREEZE → FIRING → COOLDOWN
##
## 特点：
## - 数据驱动：调用 setup(config) 传入多点弯轨、滚轨时长、伤害、冷却与色系即可复用在任意大厅
## - 零侵入 Protagonist：不改动 eevo_player.gd，仅在吸纳期间暂停主角物理/输入并赋予无敌保护
## - 真时停瞄准（对齐 D-60）：AIM_FREEZE 期间 Engine.time_scale = 0.0，以真实墙上时钟推进箭头缩短
## - 严守 D-68：炮弹直伤只扣血 + 1.2s 短晕掀盖，绝不偷偷开启 Boss 的 pinball_vulnerable 弹射态
## - 安全铁律：_exit_tree / force_abort / 重置 无条件恢复 Engine.time_scale = 1.0 并归还主角控制权

signal rail_entered(cannon: PinballRailCannon)
signal aim_started(cannon: PinballRailCannon)
signal cannon_fired(cannon: PinballRailCannon, dir: Vector3)
signal boss_hit(cannon: PinballRailCannon, damage_dealt: int)
signal cooldown_finished(cannon: PinballRailCannon)
signal feedback_requested(message: String, color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)

enum RailState {
	READY,
	ROLLING,
	AIM_FREEZE,
	FIRING,
	COOLDOWN,
}

# 静态独占锁：同一时刻全场景只允许 1 条轨道炮筒接管主角与 Engine.time_scale
static var _active_owner: PinballRailCannon = null

const CONFIRM_ACTIONS: Array[StringName] = [
	&"jump_glide", # A / Space
	&"iron_ball",  # B / F
	&"dash_jet",   # RB / Shift
	&"attack",     # X / J
]
const PLAYER_CANNON_RADIUS: float = 0.62
const TRAIL_SPAWN_INTERVAL: float = 0.03
const TRAIL_LIFETIME: float = 0.28
const RELEASE_MAX_SPEED: float = 11.0
const RELEASE_INVULN_GRACE: float = 0.45

# 配置参数（通过 setup(cfg) 数据驱动写入）
var cannon_id: StringName = &"rail_cannon"
var display_name: String = "轨道炮"
var roll_duration: float = 0.82
var aim_duration: float = 1.10
var fire_speed: float = 36.0
var max_fire_duration: float = 0.65
var cannon_damage: int = 10
var cooldown_duration: float = 11.0
var entry_radius: float = 1.35
var boss_stun_duration: float = 1.20
var node_count: int = 9
var accent_color: Color = Color(0.32, 0.94, 1.0)
var hall_bounds: Rect2 = Rect2(-18.3, 0.6, 36.6, 20.7) # [-18.3, 18.3] × [0.6, 21.3]

# 外部引用
var player: EevoPlayer = null
var boss: Node3D = null
var audio_chime: AudioChime = null

# 运行态（供 HUD 与冒烟测试直接查核）
var state: RailState = RailState.READY
var roll_progress: float = 0.0
var aim_timer: float = 0.0
var cooldown_timer: float = 0.0
var fire_timer: float = 0.0
var fire_dir: Vector3 = Vector3.DOWN
var last_aim_dir: Vector3 = Vector3.DOWN
var nodes_lit_count: int = 0
var hits_landed: int = 0
var last_damage_dealt: int = 0
var fire_count: int = 0

# 平滑折线采样与节点弧长表
var _raw_waypoints: PackedVector3Array = PackedVector3Array()
var _curve_points: PackedVector3Array = PackedVector3Array()
var _curve_lengths: PackedFloat32Array = PackedFloat32Array()
var _total_length: float = 1.0
var _node_ratios: PackedFloat32Array = PackedFloat32Array()
var _node_triggered: Array[bool] = []
var _node_flash: Array[float] = []

# 时停与输入边沿记忆
var _aim_last_ticks_usec: int = 0
var _confirm_was_down: Dictionary = {}
var _trail_timer: float = 0.0
var _anim_time: float = 0.0
var _reentry_lock_timer: float = 0.0
var _has_captured_player: bool = false
var _saved_player_physics: bool = true
var _saved_player_process: bool = true
var _saved_player_visual_visible: bool = true
var _sys_font: SystemFont = null

# 可视化节点缓存
var _entry_root: Node3D = null
var _entry_ring_mat: StandardMaterial3D = null
var _entry_core_mat: StandardMaterial3D = null
var _cooldown_bar_fill: MeshInstance3D = null
var _cooldown_bar_mat: StandardMaterial3D = null
var _tube_mats: Array[StandardMaterial3D] = []
var _node_meshes: Array[MeshInstance3D] = []
var _node_mats: Array[StandardMaterial3D] = []
var _muzzle_root: Node3D = null
var _barrel_pivot: Node3D = null
var _muzzle_ring: MeshInstance3D = null
var _muzzle_ring_mat: StandardMaterial3D = null
var _aim_arrow: Node3D = null
var _aim_arrow_mat: StandardMaterial3D = null
var _cannonball_shell: Node3D = null
var _cannonball_mat: StandardMaterial3D = null
var _label_3d: Label3D = null


## 静态安全检查：全场景是否有任意轨道炮正处于真时停瞄准态
static func is_any_aim_freezing() -> bool:
	return is_instance_valid(_active_owner) and _active_owner.state == RailState.AIM_FREEZE


## 静态安全检查：全场景是否有任意轨道炮正在接管主角
static func is_any_capturing() -> bool:
	return is_instance_valid(_active_owner) and _active_owner.is_capturing()


## 静态兜底：无条件中止当前独占轨道炮（防切换场景或异常残余 time_scale == 0.0）
static func force_abort_active(reset_cooldown: bool = false) -> void:
	if is_instance_valid(_active_owner):
		_active_owner.force_abort(reset_cooldown)
	else:
		_active_owner = null
		Engine.time_scale = 1.0


## 数据驱动初始化轨道几何、参数与外部依赖
func setup(config: Dictionary, player_ref: EevoPlayer, boss_ref: Node3D, audio_ref: AudioChime, font: SystemFont = null) -> void:
	player = player_ref
	boss = boss_ref
	audio_chime = audio_ref
	_sys_font = font

	cannon_id = StringName(config.get("id", &"rail_cannon"))
	display_name = String(config.get("display_name", "轨道炮"))
	roll_duration = float(config.get("roll_duration", 0.82))
	aim_duration = float(config.get("aim_duration", 1.10))
	fire_speed = float(config.get("fire_speed", 36.0))
	max_fire_duration = float(config.get("max_fire_duration", 0.65))
	cannon_damage = int(config.get("damage", 10))
	cooldown_duration = float(config.get("cooldown", 11.0))
	entry_radius = float(config.get("entry_radius", 1.35))
	boss_stun_duration = float(config.get("boss_stun", 1.20))
	node_count = maxi(4, int(config.get("node_count", 9)))
	accent_color = config.get("accent_color", Color(0.32, 0.94, 1.0))
	if config.has("hall_bounds"):
		hall_bounds = config["hall_bounds"]

	_raw_waypoints = PackedVector3Array()
	var pts: Array = config.get("waypoints", [])
	for p in pts:
		_raw_waypoints.append(Vector3(float(p.x), float(p.y), 0.0))

	_build_smooth_curve()
	_rebuild_visuals()
	_refresh_idle_visuals()


func _exit_tree() -> void:
	# 铁律：节点销毁时无条件恢复 Engine.time_scale = 1.0 并归还主角控制权
	force_abort(false)


func _process(_delta: float) -> void:
	# 真时停期间 delta == 0.0，必须单独用真实墙上时钟推进！
	if state == RailState.AIM_FREEZE:
		var now_usec: int = Time.get_ticks_usec()
		var raw_dt: float = clampf(float(now_usec - _aim_last_ticks_usec) / 1000000.0, 0.0, 0.1)
		_aim_last_ticks_usec = now_usec
		tick_aim_freeze(raw_dt)
		return

	_anim_time += _delta
	_update_visual_animations(_delta)


func _physics_process(delta: float) -> void:
	_reentry_lock_timer = maxf(0.0, _reentry_lock_timer - delta)

	match state:
		RailState.READY:
			_check_entry_capture()
		RailState.ROLLING:
			_process_rolling(delta)
		RailState.AIM_FREEZE:
			# 同步采样一次输入边沿，确保无头测试单帧响应
			tick_aim_freeze(0.0)
		RailState.FIRING:
			_process_firing(delta)
		RailState.COOLDOWN:
			_process_cooldown(delta)


## ── 对外状态查询与辅助方法 ──
func is_capturing() -> bool:
	return state == RailState.ROLLING or state == RailState.AIM_FREEZE or state == RailState.FIRING


func is_aim_freezing() -> bool:
	return state == RailState.AIM_FREEZE


func is_ready() -> bool:
	return state == RailState.READY


func get_entry_pos() -> Vector3:
	return _raw_waypoints[0] if not _raw_waypoints.is_empty() else global_position


func get_muzzle_pos() -> Vector3:
	return _raw_waypoints[_raw_waypoints.size() - 1] if not _raw_waypoints.is_empty() else global_position


func get_aim_arrow_ratio() -> float:
	if state != RailState.AIM_FREEZE:
		return 0.0
	return clampf(aim_timer / maxf(0.01, aim_duration), 0.0, 1.0)


func get_cooldown_ratio() -> float:
	if state != RailState.COOLDOWN:
		return 0.0
	return clampf(cooldown_timer / maxf(0.01, cooldown_duration), 0.0, 1.0)


func get_node_count() -> int:
	return _node_meshes.size()


func get_state_name() -> String:
	match state:
		RailState.READY: return "READY"
		RailState.ROLLING: return "ROLLING"
		RailState.AIM_FREEZE: return "AIM_FREEZE"
		RailState.FIRING: return "FIRING"
		RailState.COOLDOWN: return "COOLDOWN"
	return "UNKNOWN"


## 开场无害追光脉冲（仅点亮导轨灯珠提示玩家可跳入开炮）
func pulse_intro_wave() -> void:
	for i in range(_node_flash.size()):
		_node_flash[i] = maxf(_node_flash[i], 0.85 - float(i) * 0.04)


func get_node_flash_level(idx: int) -> float:
	if idx < 0 or idx >= _node_flash.size():
		return 0.0
	return _node_flash[idx]


## ── 状态 1：READY（入口待命，跳入或弹入即吸纳）──
func _check_entry_capture() -> void:
	if player == null or not is_instance_valid(player):
		return
	if _reentry_lock_timer > 0.0:
		return
	if is_instance_valid(_active_owner) and _active_owner != self:
		return
	if player.current_state == EevoPlayer.MoveState.RESPAWN or player.has_swallowed_projectile:
		return
	var entry: Vector3 = get_entry_pos()
	var diff := Vector2(player.global_position.x - entry.x, player.global_position.y - entry.y)
	if diff.length() <= entry_radius:
		try_capture_player()


## 尝试吸纳主角进入滚轨（供物理检测和冒烟测试共用）
func try_capture_player() -> bool:
	if state != RailState.READY or player == null or not is_instance_valid(player):
		return false
	if is_instance_valid(_active_owner) and _active_owner != self:
		return false
	if player.current_state == EevoPlayer.MoveState.RESPAWN or player.has_swallowed_projectile:
		return false

	_active_owner = self
	_capture_player()
	state = RailState.ROLLING
	roll_progress = 0.0
	nodes_lit_count = 0
	_trail_timer = 0.0
	for i in range(_node_triggered.size()):
		_node_triggered[i] = false
		_node_flash[i] = 0.0

	_position_player_and_shell(get_entry_pos(), 0.0)
	if _cannonball_shell != null:
		_cannonball_shell.visible = true
	if audio_chime != null:
		audio_chime.play_orb_pickup()
	rail_entered.emit(self)
	feedback_requested.emit("%s 吸纳！高速追光滚轨中…" % display_name, accent_color)
	return true


## ── 状态 2：ROLLING（沿长弯轨高速追光滚动，无敌 + 升阶音阶 + 火花拖尾）──
func _process_rolling(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		force_abort(false)
		return

	# 持续保住无敌（避免外部计时过期）
	player._invuln_timer = maxf(player._invuln_timer, 0.6)

	var prev_progress: float = roll_progress
	roll_progress = minf(1.0, roll_progress + delta / maxf(0.05, roll_duration))
	# 轻微缓入缓出，起步猛、过弯丝滑、入炮有加速冲刺感
	var eased: float = lerpf(roll_progress, roll_progress * roll_progress * (3.0 - 2.0 * roll_progress), 0.35)
	var pos: Vector3 = _sample_curve_at_ratio(eased)
	var tangent: Vector3 = _sample_tangent_at_ratio(eased)
	var angle: float = atan2(tangent.y, tangent.x)
	_position_player_and_shell(pos, angle)

	# 依次点亮经过的节点灯珠（波浪追光 + 逐级升高的清脆五声音阶！）
	for i in range(_node_ratios.size()):
		if _node_triggered[i]:
			continue
		if eased >= _node_ratios[i] or (prev_progress == 0.0 and _node_ratios[i] <= 0.01):
			_node_triggered[i] = true
			_node_flash[i] = 1.0
			nodes_lit_count += 1
			if audio_chime != null:
				audio_chime.play_bumper_pentatonic(i % 10)
			_spawn_node_burst(pos)

	# 克制数量的青金流光火花拖尾（每 0.03s 一颗，0.28s 缩消）
	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = TRAIL_SPAWN_INTERVAL
		_spawn_trail_spark(pos, 0.30)

	# 到达炮口瞬间切入真时停瞄准！
	if roll_progress >= 1.0:
		_enter_aim_freeze()


## ── 状态 3：AIM_FREEZE（炮口真时停 1.1s 墙上时钟 + 360° 瞄准 + 缩短金红箭头）──
func _enter_aim_freeze() -> void:
	# 先退出可能存在的 Boss 教学慢镜，确保解冻时不会恢复成 0.35
	if boss != null and is_instance_valid(boss) and boss.has_method("_end_tutorial_slowmo"):
		boss.call("_end_tutorial_slowmo")

	state = RailState.AIM_FREEZE
	aim_timer = aim_duration
	_aim_last_ticks_usec = Time.get_ticks_usec()

	var muzzle: Vector3 = get_muzzle_pos()
	last_aim_dir = _compute_default_aim_to_boss(muzzle)
	_position_player_and_shell(muzzle, atan2(last_aim_dir.y, last_aim_dir.x))

	# 记录当前已按住的确认键，防止滚轨前一直按着 B/A 进炮口立刻误抢射！
	_confirm_was_down.clear()
	for action in CONFIRM_ACTIONS:
		_confirm_was_down[action] = Input.is_action_pressed(action)

	Engine.time_scale = 0.0
	_update_aim_arrow_visual()
	if audio_chime != null:
		audio_chime.play_parry_ding()
	aim_started.emit(self)
	feedback_requested.emit("%s 就位！360° 瞄准 Boss · 按 A/B/RB/X 抢射（箭头缩尽自动轰出）！" % display_name, Color(1.0, 0.90, 0.32))


## 以真实墙上时间推进瞄准（公开方法供 _process 与无头冒烟测试复用）
func tick_aim_freeze(raw_dt: float) -> void:
	if state != RailState.AIM_FREEZE:
		return

	# 360° 自由摇杆 / 方向键更新瞄准角（未推方向时保持默认瞄准 Boss）
	var aim_2d: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_down", &"move_up")
	if aim_2d.length_squared() > 0.0225:
		last_aim_dir = Vector3(aim_2d.x, aim_2d.y, 0.0).normalized()

	var trigger_early: bool = false
	for action in CONFIRM_ACTIONS:
		var down: bool = Input.is_action_pressed(action)
		var was_down: bool = bool(_confirm_was_down.get(action, false))
		if down and not was_down:
			trigger_early = true
		_confirm_was_down[action] = down

	if raw_dt > 0.0:
		aim_timer = maxf(0.0, aim_timer - raw_dt)

	_update_aim_arrow_visual()

	if trigger_early or aim_timer <= 0.0:
		force_fire()


## 立即解冻并朝 last_aim_dir 轰出巨型人肉炮弹！
func force_fire() -> void:
	if state != RailState.AIM_FREEZE:
		return
	Engine.time_scale = 1.0
	fire_dir = last_aim_dir.normalized() if last_aim_dir.length_squared() > 0.01 else Vector3.DOWN
	fire_timer = 0.0
	fire_count += 1
	state = RailState.FIRING
	_trail_timer = 0.0
	if _aim_arrow != null:
		_aim_arrow.visible = false
	if _muzzle_ring != null:
		_muzzle_ring.visible = false

	var muzzle: Vector3 = get_muzzle_pos()
	_position_player_and_shell(muzzle, atan2(fire_dir.y, fire_dir.x))
	if _barrel_pivot != null:
		_barrel_pivot.rotation.z = atan2(fire_dir.y, fire_dir.x)

	if audio_chime != null:
		audio_chime.play_cannon_fire()
	_spawn_muzzle_flash(muzzle, fire_dir)
	camera_shake_requested.emit(0.36, 0.22)
	cannon_fired.emit(self, fire_dir)
	feedback_requested.emit("轰——！%s 发射（%.0f m/s）！" % [display_name, fire_speed], Color(1.0, 0.78, 0.28))


## ── 状态 4：FIRING（36~38 m/s 多子步高速人肉炮弹直线轰击，钳制厅内防穿墙）──
func _process_firing(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		force_abort(false)
		return

	player._invuln_timer = maxf(player._invuln_timer, 0.6)
	fire_timer += delta

	var pos: Vector3 = Vector3(player.global_position.x, player.global_position.y, 0.0)
	var step_dist: float = fire_speed * delta
	var substeps: int = clampi(int(ceilf(step_dist / 0.16)), 2, 6)
	var sub_dt: float = delta / float(substeps)

	var hit_boss: bool = false
	var hit_wall: bool = false

	for _s in range(substeps):
		pos += fire_dir * (fire_speed * sub_dt)

		# 优先判定命中 Boss
		if _check_boss_impact(pos):
			hit_boss = true
			break

		# 钳制在大厅内壁 [-18.3, 18.3] × [0.6, 21.3]，防止高速穿墙！
		var min_x: float = hall_bounds.position.x
		var max_x: float = hall_bounds.end.x
		var min_y: float = hall_bounds.position.y
		var max_y: float = hall_bounds.end.y
		if pos.x <= min_x or pos.x >= max_x or pos.y <= min_y or pos.y >= max_y:
			pos.x = clampf(pos.x, min_x, max_x)
			pos.y = clampf(pos.y, min_y, max_y)
			hit_wall = true
			break

	_position_player_and_shell(pos, atan2(fire_dir.y, fire_dir.x))

	# 粗青金火尾
	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.022
		_spawn_trail_spark(pos, 0.48)

	if hit_boss:
		_on_cannonball_hit_boss(pos)
		return
	if hit_wall or fire_timer >= max_fire_duration:
		var exit_vel: Vector3 = (-fire_dir * 0.25 + Vector3.UP * 0.35).normalized() * 8.5 if hit_wall else fire_dir * RELEASE_MAX_SPEED
		if exit_vel.length() > RELEASE_MAX_SPEED:
			exit_vel = exit_vel.normalized() * RELEASE_MAX_SPEED
		if hit_wall:
			_spawn_impact_burst(pos, Color(1.0, 0.78, 0.34), 8)
			if audio_chime != null:
				audio_chime.play_iron_clang()
			camera_shake_requested.emit(0.22, 0.14)
		_finish_firing_into_cooldown(pos, exit_vel)


func _check_boss_impact(cannon_pos: Vector3) -> bool:
	if boss == null or not is_instance_valid(boss):
		return false
	if boss.get("is_defeated") == true or boss.get("permanently_defeated") == true:
		return false
	var b_center: Vector3 = boss.call("get_hit_center") if boss.has_method("get_hit_center") else boss.global_position
	var b_radius: float = float(BossPinballBeetle.PINBALL_RADIUS) if boss is BossPinballBeetle else 1.25
	var diff := Vector2(cannon_pos.x - b_center.x, cannon_pos.y - b_center.y)
	return diff.length() <= b_radius + PLAYER_CANNON_RADIUS


func _on_cannonball_hit_boss(hit_pos: Vector3) -> void:
	hits_landed += 1
	var dealt: int = 0
	var was_pinball_vuln: bool = false
	if boss != null and is_instance_valid(boss) and boss.has_method("apply_damage_with_phase_lock"):
		was_pinball_vuln = (boss is BossPinballBeetle and (boss as BossPinballBeetle).is_pinball_vulnerable())
		# 严守 D-68：传入专属 &"rail_cannon" 直伤源，绝不开启 pinball_vulnerable；
		# 若 Boss 已处于 B+LB 狂欢态，则保留弹射态并加速追击，绝不打断玩家的高光波次！
		dealt = int(boss.call("apply_damage_with_phase_lock", cannon_damage, &"rail_cannon"))
		last_damage_dealt = dealt
		if dealt > 0 and boss.has_method("spawn_wave_popup"):
			var pop_txt: String = ("-%d 追击炮!" % dealt) if was_pinball_vuln else ("-%d 轨道炮!" % dealt)
			boss.call("spawn_wave_popup", pop_txt, Color(1.0, 0.94, 0.30))
		if dealt > 0 and boss.get("is_defeated") != true:
			var is_phase_trans: bool = (boss is BossPinballBeetle and (boss as BossPinballBeetle).state == BossPinballBeetle.BossState.PHASE_TRANSITION)
			if was_pinball_vuln and not is_phase_trans and boss is BossPinballBeetle:
				(boss as BossPinballBeetle).set_pinball_velocity(fire_dir * 30.0, 0.35)
			elif not is_phase_trans and boss.has_method("_enter_state") and boss is BossPinballBeetle:
				(boss as BossPinballBeetle)._enter_state(BossPinballBeetle.BossState.STUN_FLIPPED, boss_stun_duration)
			elif not is_phase_trans and boss.has_method("apply_stun"):
				boss.call("apply_stun", boss_stun_duration, fire_dir)

	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
		audio_chime.play_jackpot_chime()
	_spawn_impact_burst(hit_pos, Color(1.0, 0.90, 0.30), 16)
	hitstop_requested.emit(0.09)
	camera_shake_requested.emit(0.48, 0.28)
	boss_hit.emit(self, dealt)
	if was_pinball_vuln:
		feedback_requested.emit("%s 追击轰中！-%d HP · 弹球狂欢继续！" % [display_name, dealt], Color(1.0, 0.94, 0.30))
	else:
		feedback_requested.emit("%s 轰中 Boss！-%d HP · 短晕 %.1fs 快接 X/J 补刀！" % [display_name, dealt, boss_stun_duration], Color(1.0, 0.94, 0.30))

	# 向上弹离便于衔接空中 X/J 补刀（速率压在 <= 11.0 m/s）
	var bounce_dir: Vector3 = Vector3(-signf(fire_dir.x) * 0.42 if absf(fire_dir.x) > 0.1 else 0.35, 0.90, 0.0).normalized()
	_finish_firing_into_cooldown(hit_pos + bounce_dir * 0.45, bounce_dir * 9.5)


func _finish_firing_into_cooldown(release_pos: Vector3, release_vel: Vector3) -> void:
	_restore_player_control(release_pos, release_vel, RELEASE_INVULN_GRACE)
	if _cannonball_shell != null:
		_cannonball_shell.visible = false
	if _aim_arrow != null:
		_aim_arrow.visible = false
	if _muzzle_ring != null:
		_muzzle_ring.visible = false
	state = RailState.COOLDOWN
	cooldown_timer = cooldown_duration
	_reentry_lock_timer = 0.25
	if _active_owner == self:
		_active_owner = null


## ── 状态 5：COOLDOWN（压暗充能恢复，结束响一声清脆铃音重新点亮）──
func _process_cooldown(delta: float) -> void:
	cooldown_timer = maxf(0.0, cooldown_timer - delta)
	if cooldown_timer <= 0.0:
		state = RailState.READY
		if audio_chime != null:
			audio_chime.play_orb_pickup()
		cooldown_finished.emit(self)
		feedback_requested.emit("%s 充能完毕，重新点亮！" % display_name, accent_color)


## 安全铁律：无条件解冻 Engine.time_scale = 1.0 并把主角控制权完整归还
func force_abort(reset_cooldown: bool = false) -> void:
	if state == RailState.AIM_FREEZE or _active_owner == self:
		Engine.time_scale = 1.0
	if _has_captured_player:
		var safe_pos: Vector3 = player.global_position if (player != null and is_instance_valid(player) and player.is_inside_tree()) else get_entry_pos()
		_restore_player_control(safe_pos, Vector3.ZERO, 0.0)
	if _active_owner == self:
		_active_owner = null
	if _cannonball_shell != null:
		_cannonball_shell.visible = false
	if _aim_arrow != null:
		_aim_arrow.visible = false
	if _muzzle_ring != null:
		_muzzle_ring.visible = false

	roll_progress = 0.0
	aim_timer = 0.0
	fire_timer = 0.0
	_reentry_lock_timer = 0.0
	for i in range(_node_triggered.size()):
		_node_triggered[i] = false
		_node_flash[i] = 0.0

	if reset_cooldown:
		cooldown_timer = 0.0
		state = RailState.READY
		nodes_lit_count = 0
		hits_landed = 0
		last_damage_dealt = 0
		fire_count = 0
	elif state == RailState.ROLLING or state == RailState.AIM_FREEZE or state == RailState.FIRING:
		state = RailState.READY
	if is_inside_tree():
		_refresh_idle_visuals()


## ── 主角零侵入接管与归还 ──
func _capture_player() -> void:
	_has_captured_player = true
	_saved_player_physics = player.is_physics_processing()
	_saved_player_process = player.is_processing()
	_saved_player_visual_visible = player._visual_root.visible if player._visual_root != null else true

	# 干净收拢主角当前的临时态，防止退出炮筒后残留冲刺/弹球/磁吸/后摇
	player.exit_pinball_rally(false)
	player.stop_chime(false)
	player._exit_magnet()
	player._exit_swing()
	player._apply_collider_mode(false)
	player.current_state = EevoPlayer.MoveState.NORMAL
	player.velocity = Vector3.ZERO
	player._dash_timer = 0.0
	player._jet_timer = 0.0
	player._continuous_jet_active = false
	player._continuous_jet_is_iron = false
	player._meteor_active = false
	player._parry_window_timer = 0.0
	player._parry_tier = &""
	player._parry_whiff_recovery_timer = 0.0
	player._guard_break_knock_timer = 0.0
	player._bounce_dir_lock_timer = 0.0
	player._jump_buffer_timer = 0.0
	player._invuln_timer = 0.6

	player.set_physics_process(false)
	player.set_process(false)
	if player._visual_root != null:
		player._visual_root.visible = false
	if player._scarf_tether != null:
		player._scarf_tether.visible = false


func _restore_player_control(release_pos: Vector3, release_vel: Vector3, invuln_grace: float) -> void:
	if player != null and is_instance_valid(player):
		player.global_position = Vector3(
			clampf(release_pos.x, hall_bounds.position.x, hall_bounds.end.x),
			clampf(release_pos.y, hall_bounds.position.y, hall_bounds.end.y),
			0.0
		)
		var clamped_vel := Vector3(release_vel.x, release_vel.y, 0.0)
		if clamped_vel.length() > RELEASE_MAX_SPEED:
			clamped_vel = clamped_vel.normalized() * RELEASE_MAX_SPEED
		player.velocity = clamped_vel
		if absf(clamped_vel.x) > 0.1:
			player.facing = 1.0 if clamped_vel.x > 0.0 else -1.0
		player.current_state = EevoPlayer.MoveState.NORMAL
		player._air_dash_available = true
		player._invuln_timer = invuln_grace
		if player._visual_root != null:
			player._visual_root.visible = true
		player.set_physics_process(_saved_player_physics)
		player.set_process(_saved_player_process)
	_has_captured_player = false


func _position_player_and_shell(pos: Vector3, angle_rad: float) -> void:
	if player != null and is_instance_valid(player):
		player.global_position = Vector3(pos.x, pos.y, 0.0)
		player.velocity = Vector3.ZERO
	if _cannonball_shell != null:
		_cannonball_shell.global_position = Vector3(pos.x, pos.y, 0.24)
		_cannonball_shell.rotation.z = angle_rad


func _compute_default_aim_to_boss(origin: Vector3) -> Vector3:
	if boss != null and is_instance_valid(boss) and boss.is_inside_tree() and boss.get("is_defeated") != true:
		var target: Vector3 = boss.call("get_hit_center") if boss.has_method("get_hit_center") else boss.global_position
		var diff := Vector3(target.x - origin.x, target.y - origin.y, 0.0)
		if diff.length_squared() > 0.04:
			return diff.normalized()
	var to_center := Vector3(0.0 - origin.x, 6.0 - origin.y, 0.0)
	return to_center.normalized() if to_center.length_squared() > 0.04 else Vector3.DOWN


## ── 平滑 Catmull-Rom 弯轨与等弧长节点采样 ──
func _build_smooth_curve() -> void:
	_curve_points.clear()
	_curve_lengths.clear()
	_node_ratios.clear()
	_node_triggered.clear()
	_node_flash.clear()

	if _raw_waypoints.size() < 2:
		_curve_points.append(global_position)
		_curve_lengths.append(0.0)
		_total_length = 1.0
		return

	var seg_steps: int = 8
	var n: int = _raw_waypoints.size()
	for i in range(n - 1):
		var p0: Vector3 = _raw_waypoints[maxi(0, i - 1)]
		var p1: Vector3 = _raw_waypoints[i]
		var p2: Vector3 = _raw_waypoints[i + 1]
		var p3: Vector3 = _raw_waypoints[mini(n - 1, i + 2)]
		var steps: int = seg_steps if i < n - 2 else seg_steps + 1
		for s in range(steps):
			if i < n - 2 and s == seg_steps:
				continue
			var t: float = float(s) / float(seg_steps)
			_curve_points.append(_catmull_rom(p0, p1, p2, p3, t))
	# 确保终点严格落在配置炮口位置
	_curve_points[_curve_points.size() - 1] = _raw_waypoints[n - 1]

	var acc: float = 0.0
	_curve_lengths.append(0.0)
	for i in range(1, _curve_points.size()):
		acc += _curve_points[i].distance_to(_curve_points[i - 1])
		_curve_lengths.append(acc)
	_total_length = maxf(0.01, acc)

	for i in range(node_count):
		var r: float = float(i) / float(maxi(1, node_count - 1))
		_node_ratios.append(r)
		_node_triggered.append(false)
		_node_flash.append(0.0)


func _catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


func _sample_curve_at_ratio(ratio: float) -> Vector3:
	if _curve_points.size() < 2:
		return get_entry_pos()
	var target_len: float = clampf(ratio, 0.0, 1.0) * _total_length
	for i in range(1, _curve_lengths.size()):
		if _curve_lengths[i] >= target_len:
			var prev_l: float = _curve_lengths[i - 1]
			var seg_l: float = maxf(0.0001, _curve_lengths[i] - prev_l)
			var u: float = (target_len - prev_l) / seg_l
			return _curve_points[i - 1].lerp(_curve_points[i], u)
	return _curve_points[_curve_points.size() - 1]


func _sample_tangent_at_ratio(ratio: float) -> Vector3:
	var p_a: Vector3 = _sample_curve_at_ratio(maxf(0.0, ratio - 0.02))
	var p_b: Vector3 = _sample_curve_at_ratio(minf(1.0, ratio + 0.02))
	var diff: Vector3 = p_b - p_a
	if diff.length_squared() < 0.0001:
		return Vector3.UP
	return diff.normalized()


## ── 程序化组装高可读轨道、灯珠、旋转炮筒、真时停箭头与人肉炮弹外壳 ──
func _rebuild_visuals() -> void:
	for c in get_children():
		c.queue_free()
	_tube_mats.clear()
	_node_meshes.clear()
	_node_mats.clear()

	if _curve_points.size() < 2:
		return

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.68, 0.28)
	brass_mat.metallic = 0.82
	brass_mat.roughness = 0.26

	var dark_steel_mat := StandardMaterial3D.new()
	dark_steel_mat.albedo_color = Color(0.18, 0.22, 0.28)
	dark_steel_mat.metallic = 0.72
	dark_steel_mat.roughness = 0.36

	# 1. 半透明发光导轨管体（位于 z = -0.32，绝不遮挡前景主体）
	var tube_holder := Node3D.new()
	tube_holder.name = "RailTube"
	add_child(tube_holder)
	for i in range(1, _curve_points.size()):
		var a: Vector3 = _curve_points[i - 1]
		var b: Vector3 = _curve_points[i]
		var d: Vector3 = b - a
		var len: float = d.length()
		if len < 0.02:
			continue
		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(len + 0.14, 0.34, 0.20)
		seg.mesh = bm
		var tmat := StandardMaterial3D.new()
		tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tmat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.34)
		tmat.emission_enabled = true
		tmat.emission = accent_color
		tmat.emission_energy_multiplier = 0.75
		seg.set_surface_override_material(0, tmat)
		seg.position = Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, -0.32)
		seg.rotation.z = atan2(d.y, d.x)
		tube_holder.add_child(seg)
		_tube_mats.append(tmat)

	# 2. 等距发光导轨节点灯珠（追光波浪）
	var bead_holder := Node3D.new()
	bead_holder.name = "RailNodes"
	add_child(bead_holder)
	var bead_mesh := SphereMesh.new()
	bead_mesh.radius = 0.24
	bead_mesh.height = 0.48
	for i in range(_node_ratios.size()):
		var p: Vector3 = _sample_curve_at_ratio(_node_ratios[i])
		var bead := MeshInstance3D.new()
		bead.name = "Node_%d" % i
		bead.mesh = bead_mesh
		bead.position = Vector3(p.x, p.y, 0.06)
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = accent_color
		bmat.emission_enabled = true
		bmat.emission = accent_color
		bmat.emission_energy_multiplier = 1.3
		bead.set_surface_override_material(0, bmat)
		bead_holder.add_child(bead)
		_node_meshes.append(bead)
		_node_mats.append(bmat)

	# 3. 入口黄铜呼吸圆环 + 冷却充能条 + 简洁标签
	var entry: Vector3 = get_entry_pos()
	_entry_root = Node3D.new()
	_entry_root.name = "EntryRing"
	_entry_root.position = Vector3(entry.x, entry.y, 0.12)
	add_child(_entry_root)

	var ring := MeshInstance3D.new()
	var rt := TorusMesh.new()
	rt.inner_radius = 0.88
	rt.outer_radius = 1.08
	rt.rings = 32
	rt.ring_segments = 10
	ring.mesh = rt
	ring.rotation.x = PI * 0.5
	_entry_ring_mat = StandardMaterial3D.new()
	_entry_ring_mat.albedo_color = Color(0.98, 0.82, 0.30)
	_entry_ring_mat.metallic = 0.72
	_entry_ring_mat.roughness = 0.22
	_entry_ring_mat.emission_enabled = true
	_entry_ring_mat.emission = accent_color
	_entry_ring_mat.emission_energy_multiplier = 1.6
	ring.set_surface_override_material(0, _entry_ring_mat)
	_entry_root.add_child(ring)

	var core := MeshInstance3D.new()
	var cs := SphereMesh.new()
	cs.radius = 0.58
	cs.height = 1.16
	core.mesh = cs
	_entry_core_mat = StandardMaterial3D.new()
	_entry_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_entry_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_entry_core_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.28)
	core.set_surface_override_material(0, _entry_core_mat)
	_entry_root.add_child(core)

	# 入口下方迷你充能条（COOLDOWN 时清晰显示恢复进度）
	var bar_bg := MeshInstance3D.new()
	var bg_mesh := BoxMesh.new()
	bg_mesh.size = Vector3(1.6, 0.16, 0.08)
	bar_bg.mesh = bg_mesh
	bar_bg.position = Vector3(0.0, -1.32, 0.12)
	bar_bg.set_surface_override_material(0, dark_steel_mat)
	_entry_root.add_child(bar_bg)

	_cooldown_bar_fill = MeshInstance3D.new()
	var fill_mesh := BoxMesh.new()
	fill_mesh.size = Vector3(1.52, 0.11, 0.10)
	_cooldown_bar_fill.mesh = fill_mesh
	_cooldown_bar_fill.position = Vector3(0.0, -1.32, 0.14)
	_cooldown_bar_mat = StandardMaterial3D.new()
	_cooldown_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cooldown_bar_mat.albedo_color = Color(1.0, 0.88, 0.30)
	_cooldown_bar_fill.set_surface_override_material(0, _cooldown_bar_mat)
	_entry_root.add_child(_cooldown_bar_fill)

	_label_3d = Label3D.new()
	_label_3d.text = "%s\n%d伤 · 跳入!" % [display_name, cannon_damage]
	_label_3d.font_size = 28
	_label_3d.pixel_size = 0.011
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.no_depth_test = true
	_label_3d.outline_size = 7
	_label_3d.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	_label_3d.modulate = Color(1.0, 0.92, 0.42) if cannon_damage >= 14 else Color(0.46, 0.98, 1.0)
	_label_3d.position = Vector3(0.0, 1.48, 0.36)
	if _sys_font != null:
		_label_3d.font = _sys_font
	_label_3d.add_to_group(&"cjk_label3d")
	_entry_root.add_child(_label_3d)

	# 4. 高空出口炮筒（基座环 + 可 360° 旋转炮管 + 收束提示环）
	var muzzle: Vector3 = get_muzzle_pos()
	_muzzle_root = Node3D.new()
	_muzzle_root.name = "CannonMuzzle"
	_muzzle_root.position = Vector3(muzzle.x, muzzle.y, 0.18)
	add_child(_muzzle_root)

	var base_ring := MeshInstance3D.new()
	var br_t := TorusMesh.new()
	br_t.inner_radius = 0.62
	br_t.outer_radius = 0.88
	br_t.rings = 28
	br_t.ring_segments = 10
	base_ring.mesh = br_t
	base_ring.rotation.x = PI * 0.5
	base_ring.set_surface_override_material(0, brass_mat)
	_muzzle_root.add_child(base_ring)

	_barrel_pivot = Node3D.new()
	_barrel_pivot.name = "BarrelPivot"
	_muzzle_root.add_child(_barrel_pivot)

	var barrel := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.46
	cyl.bottom_radius = 0.66
	cyl.height = 1.65
	cyl.radial_segments = 20
	barrel.mesh = cyl
	barrel.rotation.z = -PI * 0.5
	barrel.position = Vector3(0.62, 0.0, 0.0)
	barrel.set_surface_override_material(0, dark_steel_mat)
	_barrel_pivot.add_child(barrel)

	var lip := MeshInstance3D.new()
	var lip_t := TorusMesh.new()
	lip_t.inner_radius = 0.36
	lip_t.outer_radius = 0.54
	lip_t.rings = 24
	lip_t.ring_segments = 8
	lip.mesh = lip_t
	lip.rotation.y = PI * 0.5
	lip.position = Vector3(1.42, 0.0, 0.0)
	lip.set_surface_override_material(0, brass_mat)
	_barrel_pivot.add_child(lip)

	# 炮口真时停收束外环
	_muzzle_ring = MeshInstance3D.new()
	_muzzle_ring.name = "AimFreezeRing"
	var mr_t := TorusMesh.new()
	mr_t.inner_radius = 1.15
	mr_t.outer_radius = 1.32
	mr_t.rings = 32
	mr_t.ring_segments = 8
	_muzzle_ring.mesh = mr_t
	_muzzle_ring.rotation.x = PI * 0.5
	_muzzle_ring_mat = StandardMaterial3D.new()
	_muzzle_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_muzzle_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_ring_mat.albedo_color = Color(1.0, 0.92, 0.34, 0.92)
	_muzzle_ring.set_surface_override_material(0, _muzzle_ring_mat)
	_muzzle_ring.visible = false
	_muzzle_root.add_child(_muzzle_ring)

	# 5. 真时停粗壮缩短瞄准箭头（亮金 → 橙红线性缩至 0，对齐 D-60 视觉手感）
	_aim_arrow = Node3D.new()
	_aim_arrow.name = "CannonAimArrow"
	_aim_arrow.visible = false
	_muzzle_root.add_child(_aim_arrow)

	_aim_arrow_mat = StandardMaterial3D.new()
	_aim_arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_arrow_mat.albedo_color = Color(1.0, 0.92, 0.34, 0.98)

	var shaft := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(2.8, 0.30, 0.14)
	shaft.mesh = sm
	shaft.position = Vector3(2.15, 0.0, 0.35)
	shaft.set_surface_override_material(0, _aim_arrow_mat)
	_aim_arrow.add_child(shaft)

	var tip := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.0
	tm.bottom_radius = 0.62
	tm.height = 0.96
	tip.mesh = tm
	tip.rotation.z = -PI * 0.5
	tip.position = Vector3(3.85, 0.0, 0.35)
	tip.set_surface_override_material(0, _aim_arrow_mat)
	_aim_arrow.add_child(tip)

	# 6. 滚轨 / 炮弹飞行时的发光人肉炮弹外壳
	_cannonball_shell = Node3D.new()
	_cannonball_shell.name = "HumanCannonballShell"
	_cannonball_shell.top_level = true
	_cannonball_shell.visible = false
	add_child(_cannonball_shell)

	_cannonball_mat = StandardMaterial3D.new()
	_cannonball_mat.albedo_color = Color(0.96, 0.98, 1.0)
	_cannonball_mat.emission_enabled = true
	_cannonball_mat.emission = Color(0.42, 0.96, 1.0)
	_cannonball_mat.emission_energy_multiplier = 3.2

	var ball := MeshInstance3D.new()
	var bs := SphereMesh.new()
	bs.radius = 0.54
	bs.height = 1.08
	ball.mesh = bs
	ball.set_surface_override_material(0, _cannonball_mat)
	_cannonball_shell.add_child(ball)

	var aura := MeshInstance3D.new()
	var at := TorusMesh.new()
	at.inner_radius = 0.58
	at.outer_radius = 0.76
	at.rings = 24
	at.ring_segments = 8
	aura.mesh = at
	aura.rotation.x = PI * 0.5
	var amat := StandardMaterial3D.new()
	amat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	amat.albedo_color = Color(1.0, 0.88, 0.28)
	aura.set_surface_override_material(0, amat)
	_cannonball_shell.add_child(aura)


## ── 实时视觉刷新（呼吸环、节点波浪追光、冷却进度、炮口预瞄与箭头缩短）──
func _refresh_idle_visuals() -> void:
	if _cooldown_bar_fill != null:
		_cooldown_bar_fill.scale.x = 1.0
		_cooldown_bar_mat.albedo_color = Color(1.0, 0.90, 0.34)
	if _barrel_pivot != null:
		var def_dir: Vector3 = _compute_default_aim_to_boss(get_muzzle_pos())
		_barrel_pivot.rotation.z = atan2(def_dir.y, def_dir.x)


func _update_aim_arrow_visual() -> void:
	if _aim_arrow == null or _muzzle_ring == null or _barrel_pivot == null:
		return
	var ratio: float = get_aim_arrow_ratio()
	var angle: float = atan2(last_aim_dir.y, last_aim_dir.x)
	_barrel_pivot.rotation.z = angle
	_aim_arrow.visible = true
	_aim_arrow.rotation.z = angle
	_aim_arrow.scale = Vector3(maxf(0.02, ratio), lerpf(0.62, 1.08, ratio), 1.0)
	if _aim_arrow_mat != null:
		_aim_arrow_mat.albedo_color = Color(1.0, 0.28, 0.12, 0.98).lerp(Color(1.0, 0.92, 0.34, 0.98), ratio)

	_muzzle_ring.visible = true
	var ring_s: float = lerpf(0.65, 2.25, ratio)
	_muzzle_ring.scale = Vector3(ring_s, ring_s, 1.0)
	if _muzzle_ring_mat != null:
		_muzzle_ring_mat.albedo_color = Color(1.0, 0.34, 0.14, 0.95).lerp(Color(1.0, 0.94, 0.38, 0.90), ratio)

	if _cannonball_shell != null and _cannonball_mat != null:
		_cannonball_mat.emission = Color(1.0, 0.80, 0.26).lerp(Color(0.46, 0.98, 1.0), ratio)
		_cannonball_mat.emission_energy_multiplier = 3.8


func _update_visual_animations(delta: float) -> void:
	var cooling: bool = (state == RailState.COOLDOWN)
	var rolling: bool = (state == RailState.ROLLING)

	if _entry_root != null and _entry_ring_mat != null and _entry_core_mat != null:
		if cooling:
			_entry_ring_mat.albedo_color = Color(0.32, 0.34, 0.38)
			_entry_ring_mat.emission_energy_multiplier = 0.20
			_entry_core_mat.albedo_color = Color(0.28, 0.32, 0.38, 0.12)
			_entry_root.scale = Vector3.ONE
		else:
			var pulse: float = 1.0 + 0.08 * sin(_anim_time * 5.2)
			_entry_root.scale = Vector3(pulse, pulse, 1.0)
			_entry_ring_mat.albedo_color = Color(0.98, 0.82, 0.30)
			_entry_ring_mat.emission_energy_multiplier = 1.55 + 0.55 * sin(_anim_time * 6.0)
			_entry_core_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.26 + 0.12 * sin(_anim_time * 6.0))

	if _cooldown_bar_fill != null and _cooldown_bar_mat != null:
		if cooling:
			var ready_ratio: float = clampf(1.0 - get_cooldown_ratio(), 0.0, 1.0)
			_cooldown_bar_fill.scale.x = maxf(0.02, ready_ratio)
			_cooldown_bar_mat.albedo_color = Color(0.42, 0.72, 0.84)
		else:
			_cooldown_bar_fill.scale.x = 1.0
			_cooldown_bar_mat.albedo_color = Color(1.0, 0.90, 0.34)
	if _label_3d != null:
		if cooling:
			_label_3d.text = "%s\n充能 %ds" % [display_name, int(ceilf(cooldown_timer))]
			_label_3d.modulate = Color(0.68, 0.78, 0.86)
		elif state == RailState.AIM_FREEZE or state == RailState.ROLLING:
			_label_3d.text = "%s\n开炮中!" % display_name
			_label_3d.modulate = Color(1.0, 0.96, 0.42)
		else:
			_label_3d.text = "%s\n%d伤 · 跳入!" % [display_name, cannon_damage]
			_label_3d.modulate = Color(1.0, 0.92, 0.42) if cannon_damage >= 14 else Color(0.46, 0.98, 1.0)

	if _barrel_pivot != null and state != RailState.FIRING:
		var preview_dir: Vector3 = _compute_default_aim_to_boss(get_muzzle_pos())
		_barrel_pivot.rotation.z = lerp_angle(_barrel_pivot.rotation.z, atan2(preview_dir.y, preview_dir.x), minf(1.0, delta * 8.0))

	# 导轨节点波浪追光动画
	var total_nodes: int = _node_meshes.size()
	for i in range(total_nodes):
		_node_flash[i] = maxf(0.0, _node_flash[i] - delta * 2.1)
		var mat: StandardMaterial3D = _node_mats[i]
		var mesh: MeshInstance3D = _node_meshes[i]
		if _node_flash[i] > 0.01:
			# 滚轨经过时爆亮变金白并渐隐缩放！
			var f: float = _node_flash[i]
			mat.albedo_color = accent_color.lerp(Color(1.0, 0.97, 0.72), f)
			mat.emission = accent_color.lerp(Color(1.0, 0.92, 0.42), f)
			mat.emission_energy_multiplier = 1.2 + f * 4.5
			var s: float = 1.0 + f * 0.78
			mesh.scale = Vector3(s, s, s)
		elif cooling:
			mat.albedo_color = Color(0.28, 0.34, 0.40)
			mat.emission_energy_multiplier = 0.16
			mesh.scale = Vector3(0.75, 0.75, 0.75)
		else:
			var wave: float = 0.35 + 0.65 * maxf(0.0, sin(_anim_time * 4.2 - float(i) * 0.65))
			mat.albedo_color = accent_color.lerp(Color(1.0, 0.92, 0.48), wave * 0.45)
			mat.emission = accent_color
			mat.emission_energy_multiplier = 0.65 + wave * (2.1 if rolling else 1.25)
			var idle_s: float = 0.90 + wave * 0.28
			mesh.scale = Vector3(idle_s, idle_s, idle_s)

	for i in range(_tube_mats.size()):
		var tmat: StandardMaterial3D = _tube_mats[i]
		if cooling:
			tmat.albedo_color = Color(0.26, 0.32, 0.40, 0.16)
			tmat.emission_energy_multiplier = 0.12
		elif rolling:
			tmat.albedo_color = Color(1.0, 0.88, 0.34, 0.56)
			tmat.emission_energy_multiplier = 2.0
		else:
			var flow: float = 0.5 + 0.5 * sin(_anim_time * 3.8 - float(i) * 0.35)
			tmat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.24 + flow * 0.20)
			tmat.emission_energy_multiplier = 0.60 + flow * 0.65

	if _cannonball_shell != null and _cannonball_mat != null:
		if state == RailState.FIRING:
			_cannonball_mat.emission = Color(1.0, 0.78, 0.26)
			_cannonball_mat.emission_energy_multiplier = 4.2
			_cannonball_shell.scale = Vector3(1.18, 0.96, 1.0)
		elif state == RailState.ROLLING:
			_cannonball_mat.emission = accent_color
			_cannonball_mat.emission_energy_multiplier = 3.2
			_cannonball_shell.scale = Vector3.ONE


## ── 轻量级流光火花特效（数量严格克制不掉帧）──
func _spawn_trail_spark(origin: Vector3, radius: float) -> void:
	var spark := MeshInstance3D.new()
	spark.top_level = true
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	spark.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var tint: Color = Color(1.0, 0.88, 0.32, 0.88) if randf() > 0.45 else Color(0.36, 0.96, 1.0, 0.88)
	mat.albedo_color = tint
	spark.set_surface_override_material(0, mat)
	add_child(spark)
	spark.global_position = Vector3(origin.x, origin.y, 0.16)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(spark, "scale", Vector3(0.14, 0.14, 0.14), TRAIL_LIFETIME)
	tw.tween_property(mat, "albedo_color:a", 0.0, TRAIL_LIFETIME)
	tw.chain().tween_callback(spark.queue_free)


func _spawn_node_burst(origin: Vector3) -> void:
	var ring := MeshInstance3D.new()
	ring.top_level = true
	var torus := TorusMesh.new()
	torus.inner_radius = 0.25
	torus.outer_radius = 0.36
	torus.rings = 20
	torus.ring_segments = 6
	ring.mesh = torus
	ring.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.96, 0.62, 0.92)
	ring.set_surface_override_material(0, mat)
	add_child(ring)
	ring.global_position = Vector3(origin.x, origin.y, 0.18)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(3.2, 3.2, 1.0), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.26)
	tw.chain().tween_callback(ring.queue_free)


func _spawn_muzzle_flash(origin: Vector3, dir: Vector3) -> void:
	_spawn_node_burst(origin + dir * 1.1)
	_spawn_impact_burst(origin + dir * 1.2, Color(1.0, 0.86, 0.30), 10)


func _spawn_impact_burst(origin: Vector3, color: Color, count: int) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.20, 0.20, 0.08)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	for i in range(count):
		var sp := MeshInstance3D.new()
		sp.top_level = true
		sp.mesh = box
		sp.set_surface_override_material(0, mat)
		add_child(sp)
		sp.global_position = Vector3(origin.x, origin.y, 0.38)
		var ang: float = TAU * float(i) / float(maxi(1, count)) + randf_range(-0.2, 0.2)
		var target: Vector3 = Vector3(origin.x, origin.y, 0.38) + Vector3(cos(ang), sin(ang), 0.0) * randf_range(1.6, 3.8)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sp, "global_position", target, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(sp, "scale", Vector3.ZERO, 0.34)
		tw.chain().tween_callback(sp.queue_free)
