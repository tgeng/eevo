extends Node3D

## 08 · 双环飞车 Boss（A3 · 司辰轮廊车）单屏剖视枢纽舱总控
## - 场地：34m × 30m 固定平视一屏全收（Camera z=37.0, y=-1.4, fov=48°）
## - 外环（R=12.2m）：24 段 SOLID 环形壳体 + 4 座 ◉ 充电坞（12/3/6/9 点钟）+ 左右无磁环攀爬阶梯（y=-7.5..+7.5, 2.5m 一级）
## - 内环（r=6.8m）：4 段 55° 镂空弧形钢桥 + 35° 大豁口（平时静止！Y 敲钟 3.0s CD / Boss 被截停或撞换向栓 时伴随 0.8s 金箭头+棘轮声平滑转 90°）
## - 中心 0.0g 水青玻璃井（r=3.8m）：P1 进入平滑切 player.gravity_strength = 0.0（D-76/D-79 360° 水母+按 A 刹车），离开恢复 34.0；P2 全舱切 0.0g！
## - 2 块可选 BRITTLE 捷径脆板（B+RB 击碎并自动再生）+ 4 个沿 45° 豁口对齐的 GrappleAnchor 辐条吊环（RT）

const OUTER_RING_RADIUS: float = 12.2
const OUTER_RING_THICKNESS: float = 1.3
const OUTER_SEGMENTS: int = 24
const INNER_RING_RADIUS: float = 6.8
const INNER_BRIDGE_COUNT: int = 4
const INNER_BRIDGE_ARC_DEG: float = 55.0
const INNER_BRIDGE_GAP_DEG: float = 35.0
const INNER_BRIDGE_SUBSEGS: int = 5
const INNER_BRIDGE_THICKNESS: float = 0.44
const CORE_WELL_RADIUS: float = 3.8

const NORMAL_GRAVITY: float = 34.0
const BRIDGE_ROTATE_DURATION: float = 0.80
const BRIDGE_ROTATE_CD: float = 3.00
const BRIDGE_ROTATE_STEP_DEG: float = 90.0
const BRITTLE_REGEN_DELAY: float = 9.0

const DOCK_COUNT: int = 4
const DOCK_ANGLES: Array[float] = [PI * 0.5, 0.0, -PI * 0.5, PI] # 12 / 3 / 6 / 9 点钟
const DOCK_EXTINGUISH_RADIUS: float = 2.0
const LADDER_Y_LEVELS: Array[float] = [-7.5, -5.0, -2.5, 0.0, 2.5, 5.0, 7.5]

const CORE_SPARK_INTERVAL: float = 4.6
const CORE_SPARK_WINDUP: float = 1.25
const CORE_SPARK_ACTIVE: float = 0.85

const PLAYER_START_POS := Vector3(-4.2, -10.3, 0.0)

@onready var camera: Camera3D = $Camera3D
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var audio_chime: AudioChime = $AudioChime
@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossRingCar = $BossRingCar
@onready var arena_root: Node3D = $Arena
@onready var ring_parts_root: Node3D = $RingParts
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeText
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var bridge_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BridgeStatusLabel
@onready var dock_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/DockStatusLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var priority_banner_label: Label = $HUD/PriorityBanner/Panel/Label
@onready var priority_banner_panel: PanelContainer = $HUD/PriorityBanner/Panel
@onready var retry_button: Button = $HUD/TopRight/RetryButton

# 对外可读状态（供 HUD、RoomEnv 与冒烟测试断言）
var chamber_gravity_g: float = 1.0
var chamber_in_vacuum: bool = false
var inner_ring_angle_deg: float = 0.0
var inner_ring_rotating: bool = false
var inner_ring_rotate_cd: float = 0.0
var inner_ring_step_count: int = 0
var player_in_core_well: bool = false
var arena_all_zero_g: bool = false
var dock_extinguish_count: int = 0
var ring_wave_spawn_count: int = 0
var demo_pulse_spawn_count: int = 0
var lt_lock_trigger_count: int = 0
var core_spark_active: bool = false
var p2_bridge_shield_active: bool = false

var _rot_start_deg: float = 0.0
var _rot_target_deg: float = 0.0
var _rot_elapsed: float = 0.0
var _rot_ratchet_step: int = 0
var _last_player_overcharge: float = 0.0
var _suppress_lt_detect: bool = false
var _boss_prev_pos := Vector2.ZERO
var _topple_puff_timer: float = 0.0

# 中心井轻量扫电计时
var _core_spark_timer: float = 3.2
var _core_spark_windup_left: float = 0.0
var _core_spark_active_left: float = 0.0
var _core_spark_angle: float = 0.0

# 视觉与动态对象池
var _inner_ring_root: Node3D
var _gold_arrow_root: Node3D
var _gold_arrow_mat: StandardMaterial3D
var _bridge_shield_mats: Array[StandardMaterial3D] = []
var _bridge_base_mats: Array[Dictionary] = []
var _core_glass_mat: StandardMaterial3D
var _core_spark_bar: MeshInstance3D
var _core_spark_mat: StandardMaterial3D
var _dock_nodes: Array[Node3D] = []
var _dock_mats: Array[StandardMaterial3D] = []
var _dock_progress_rings: Array[MeshInstance3D] = []
var _active_dock_idx: int = -1
var _brittle_plates: Array[Dictionary] = []
var _ring_waves: Array[Dictionary] = []
var _demo_pulses: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont

var _prev_retry_down: bool = false
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _hitstop_active: bool = false
var _anim_time: float = 0.0
var _base_bg_color := Color(0.055, 0.095, 0.135)
var _p2_bg_color := Color(0.045, 0.125, 0.175)


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_build_backdrop_and_rails()
	_build_outer_ring()
	_build_climb_ladders()
	_build_charging_docks()
	_build_inner_ring_bridges()
	_build_core_well()
	_build_brittle_shortcuts()
	_build_grapple_spokes()
	_build_hp_pips()
	_apply_cjk_system_font()

	if camera != null:
		camera.position = Vector3(0.0, -1.4, 37.0)
		camera.rotation = Vector3.ZERO
		camera.fov = 48.0

	if player != null:
		player.audio_chime = audio_chime
		player.respawn_position = PLAYER_START_POS
		player.global_position = PLAYER_START_POS
		player.gravity_strength = NORMAL_GRAVITY
		player.gravity_dir = Vector3(0.0, -1.0, 0.0)
		player.in_vacuum = false
		_last_player_overcharge = player.overcharge_energy
		player.stats_changed.connect(_on_player_stats_changed)
		player.state_feedback.connect(_show_toast)
		player.chime_started.connect(_on_player_chime_started)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if boss != null:
		boss.audio_chime = audio_chime
		boss.set_player_ref(player)
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.demo_pulse_requested.connect(_on_demo_pulse_requested)
		boss.dock_charge_started.connect(_on_dock_charge_started)
		boss.dock_charge_progress.connect(_on_dock_charge_progress)
		boss.dock_charge_completed.connect(_on_dock_charge_completed)
		boss.dock_charge_cancelled.connect(_on_dock_charge_cancelled)
		boss.bridge_flick_requested.connect(_on_bridge_flick_requested)
		boss.boss_feedback.connect(_show_toast)
		boss.camera_shake_requested.connect(_on_camera_shake)
		boss.hitstop_requested.connect(_on_hitstop)
		boss.defeated_signal.connect(_on_boss_defeated)
		boss.wake_up()
		_boss_prev_pos = Vector2(boss.global_position.x, boss.global_position.y)

	if retry_button != null:
		retry_button.pressed.connect(reset_fight)

	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("08 · 双环飞车：红激光加速迎头 [B+LB] 截停 · 停坞 [LB] 吞镖灭坞 · [Y] 转内环钢桥！", Color(1.0, 0.88, 0.34))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_toast_timer = maxf(0.0, _toast_timer - delta)
	if _toast_timer <= 0.0 and toast_label != null and toast_label.text != "":
		toast_label.text = ""

	var r_down: bool = Input.is_physical_key_pressed(KEY_R)
	if r_down and not _prev_retry_down:
		reset_fight()
		_prev_retry_down = r_down
		return
	_prev_retry_down = r_down

	# D-60 真时停时冻结舞台，保留极稳瞄准体验
	if player != null and player.has_swallowed_projectile:
		_update_camera_shake(delta)
		return

	_tick_player_gravity_zone()
	_tick_inner_ring(delta)
	_tick_core_spark(delta)
	_tick_brittle_regen(delta)
	_check_swallow_shots_vs_docks()
	_check_p2_bridge_brake_intercept()
	_tick_demo_pulses(delta)
	_tick_ring_waves(delta)
	_tick_topple_puffs(delta)
	_tick_sparks(delta)
	_update_dock_visuals()
	_update_camera_shake(delta)
	_refresh_boss_hud()
	if boss != null and is_instance_valid(boss):
		_boss_prev_pos = Vector2(boss.global_position.x, boss.global_position.y)


## ── 1. RoomEnv 环境挂钩 & 重力切换（D-85 / D-92：严禁私自覆写 player.in_vacuum！） ──
func set_chamber_gravity(gravity_g: float) -> void:
	chamber_gravity_g = clampf(gravity_g, 0.0, 2.5)
	_tick_player_gravity_zone()
	_refresh_player_hud()


func set_vacuum_mode(vac: bool) -> void:
	chamber_in_vacuum = vac
	if player != null and is_instance_valid(player):
		player.set_in_vacuum(vac)
	_refresh_player_hud()


func _effective_outer_gravity() -> float:
	if arena_all_zero_g or chamber_gravity_g < 0.15:
		return 0.0
	return NORMAL_GRAVITY * chamber_gravity_g


func _tick_player_gravity_zone() -> void:
	if player == null or not is_instance_valid(player):
		return
	var outer_g: float = _effective_outer_gravity()
	if outer_g <= 0.001:
		player_in_core_well = Vector2(player.global_position.x, player.global_position.y).length() <= CORE_WELL_RADIUS
		if absf(player.gravity_strength) > 0.001:
			player.gravity_strength = 0.0
			player.gravity_dir = Vector3.ZERO
		return

	var dist: float = Vector2(player.global_position.x, player.global_position.y).length()
	var inside_now: bool = dist <= CORE_WELL_RADIUS
	if inside_now != player_in_core_well:
		player_in_core_well = inside_now
		if inside_now:
			player.gravity_strength = 0.0
			player.gravity_dir = Vector3.ZERO
			if chamber_in_vacuum:
				_show_toast("进入 0.0g 真空核心井！纯惯性滑行 · [RB] 喷气转向！", Color(0.76, 0.88, 1.0))
			else:
				_show_toast("进入 0.0g 玻璃核心井！A 水母推进 / 按住 A 急刹抄近道！", Color(0.42, 0.96, 1.0))
		else:
			player.gravity_strength = outer_g
			player.gravity_dir = Vector3(0.0, -1.0, 0.0)
			_show_toast("离开核心井 · 恢复 %.1fg 外环重力" % chamber_gravity_g, Color(0.88, 0.82, 0.56))
	elif not player_in_core_well and not is_equal_approx(player.gravity_strength, outer_g):
		player.gravity_strength = outer_g
		player.gravity_dir = Vector3(0.0, -1.0, 0.0)


## ── 2. 内环 4×55° 钢桥纯触发 90° 旋转（Y 3s CD / 截停 / 换向栓 / Boss 偶发拨桥） ──
func _on_player_chime_started() -> void:
	if request_rotate_inner_ring(&"player_y"):
		_show_toast("拨响制动钟！内环 4 段钢桥旋转 90°！", Color(1.0, 0.88, 0.30))
	elif inner_ring_rotating:
		_show_toast("内环钢桥正在旋转锁定中", Color(0.82, 0.84, 0.88))
	elif inner_ring_rotate_cd > 0.0:
		_show_toast("制动钟冷却 %.1fs（LT 锁轮磁爆可立即清零！）" % inner_ring_rotate_cd, Color(0.86, 0.72, 0.44))


func _on_bridge_flick_requested(reason: StringName) -> void:
	# 截停 / 换向栓 / Boss 偶发拨桥强制忽略玩家 CD（若已在转则跳过）
	request_rotate_inner_ring(reason, true)


func request_rotate_inner_ring(source: StringName, ignore_cd: bool = false) -> bool:
	if inner_ring_rotating:
		return false
	if not ignore_cd and inner_ring_rotate_cd > 0.0:
		return false
	inner_ring_rotating = true
	if source == &"player_y":
		inner_ring_rotate_cd = BRIDGE_ROTATE_CD
	_rot_start_deg = inner_ring_angle_deg
	_rot_target_deg = inner_ring_angle_deg + BRIDGE_ROTATE_STEP_DEG
	_rot_elapsed = 0.0
	_rot_ratchet_step = 0
	inner_ring_step_count += 1
	if _gold_arrow_root != null:
		_gold_arrow_root.visible = true
	if audio_chime != null:
		audio_chime.play_flipper_snap()
	return true


func _tick_inner_ring(delta: float) -> void:
	inner_ring_rotate_cd = maxf(0.0, inner_ring_rotate_cd - delta)
	if not inner_ring_rotating:
		if _gold_arrow_root != null:
			_gold_arrow_root.visible = false
		return

	_rot_elapsed += delta
	var t: float = clampf(_rot_elapsed / BRIDGE_ROTATE_DURATION, 0.0, 1.0)
	# 平滑加减速模拟沉重棘轮钢桥
	var smooth_t: float = t * t * (3.0 - 2.0 * t)
	inner_ring_angle_deg = lerpf(_rot_start_deg, _rot_target_deg, smooth_t)
	if _inner_ring_root != null:
		_inner_ring_root.rotation.z = deg_to_rad(inner_ring_angle_deg)
	if _gold_arrow_root != null:
		_gold_arrow_root.rotation.z = deg_to_rad(inner_ring_angle_deg)
		if _gold_arrow_mat != null:
			_gold_arrow_mat.emission_energy_multiplier = 2.4 + sin(_anim_time * 24.0) * 0.9

	# 棘轮声节奏（0.0 / 0.28 / 0.56s 三声轻脆齿轮卡位）
	var expected_step: int = int(floorf(_rot_elapsed / 0.28))
	if expected_step > _rot_ratchet_step and expected_step <= 2:
		_rot_ratchet_step = expected_step
		if audio_chime != null:
			audio_chime.play_flipper_snap()

	# D-40 防夹人温和推开
	_apply_d40_bridge_push()

	if t >= 1.0:
		inner_ring_angle_deg = fposmod(_rot_target_deg, 360.0)
		inner_ring_rotating = false
		if _inner_ring_root != null:
			_inner_ring_root.rotation.z = deg_to_rad(inner_ring_angle_deg)
		if _gold_arrow_root != null:
			_gold_arrow_root.visible = false
		if audio_chime != null:
			audio_chime.play_iron_clang()


func _apply_d40_bridge_push() -> void:
	if player == null or not is_instance_valid(player):
		return
	var p := Vector2(player.global_position.x, player.global_position.y)
	var dist: float = p.length()
	if dist < INNER_RING_RADIUS - 0.65 or dist > INNER_RING_RADIUS + 0.65:
		return
	var p_ang_deg: float = fposmod(rad_to_deg(atan2(p.y, p.x)), 360.0)
	if is_angle_on_inner_bridge(p_ang_deg):
		var radial: Vector2 = p.normalized()
		var push_dist: float = INNER_RING_RADIUS + (0.78 if dist >= INNER_RING_RADIUS else -0.78)
		player.global_position.x = radial.x * push_dist
		player.global_position.y = radial.y * push_dist


## 判断某极角（度）是否落在当前 4 段 55° 内环钢桥任意一段上
func is_angle_on_inner_bridge(angle_deg: float) -> bool:
	var half_span: float = INNER_BRIDGE_ARC_DEG * 0.5
	var norm_a: float = fposmod(angle_deg, 360.0)
	for i in range(INNER_BRIDGE_COUNT):
		var center_deg: float = fposmod(inner_ring_angle_deg + float(i) * 90.0, 360.0)
		var diff: float = absf(fposmod(norm_a - center_deg + 180.0, 360.0) - 180.0)
		if diff <= half_span:
			return true
	return false


## ── 3. P2 钢桥「导磁制动护盾」拦截跨芯飞冲 Boss（含段中点防隧穿校验） ──
func _check_p2_bridge_brake_intercept() -> void:
	if boss == null or boss.is_defeated or boss.phase != 2:
		return
	if boss.state != BossRingCar.CarState.CROSS_CORE_CHARGE:
		return
	var b_pos := Vector2(boss.global_position.x, boss.global_position.y)
	var sample_pts: Array[Vector2] = [b_pos, _boss_prev_pos.lerp(b_pos, 0.5)]
	for sp in sample_pts:
		var dist: float = sp.length()
		if dist >= INNER_RING_RADIUS - 0.68 and dist <= INNER_RING_RADIUS + 0.68:
			var ang_deg: float = fposmod(rad_to_deg(atan2(sp.y, sp.x)), 360.0)
			if is_angle_on_inner_bridge(ang_deg):
				_spawn_spark_burst(boss.global_position, 18, Color(0.42, 0.96, 1.0))
				boss.trigger_bridge_brake_block()
				return


## ── 4. LT 锁轮磁爆检测（侦测 1 格 100.0 爆槽消耗，不改 eevo_player.gd！） ──
func _on_player_stats_changed() -> void:
	if player != null and not _suppress_lt_detect:
		var cur_oc: float = player.overcharge_energy
		if _last_player_overcharge - cur_oc >= EevoPlayer.ULTIMATE_COST - 1.0 and player.current_state != EevoPlayer.MoveState.RESPAWN:
			trigger_magnetic_wheel_lock()
		_last_player_overcharge = cur_oc
	elif player != null:
		_last_player_overcharge = player.overcharge_energy
	_refresh_player_hud()


func trigger_magnetic_wheel_lock() -> void:
	lt_lock_trigger_count += 1
	inner_ring_rotate_cd = 0.0
	_spawn_spark_burst(player.global_position if player != null else Vector3.ZERO, 12, Color(1.0, 0.88, 0.30))
	if boss != null and not boss.is_defeated:
		_spawn_spark_burst(boss.global_position, 14, Color(0.42, 0.96, 1.0))
		boss.apply_magnetic_wheel_lock()


## ── 5. ◉ 充电坞与吞镖熄灭中断（D-87：电浪本身不可弹反！） ──
func _on_demo_pulse_requested(world_pos: Vector3) -> void:
	demo_pulse_spawn_count += 1
	var wave_node := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.95
	torus.outer_radius = 1.00
	torus.rings = 40
	torus.ring_segments = 8
	wave_node.mesh = torus
	wave_node.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.38, 0.94, 1.0, 0.72)
	mat.emission_enabled = true
	mat.emission = Color(0.32, 0.90, 1.0)
	mat.emission_energy_multiplier = 2.0
	wave_node.set_surface_override_material(0, mat)
	ring_parts_root.add_child(wave_node)
	wave_node.global_position = Vector3(world_pos.x, world_pos.y, 0.25)
	_demo_pulses.append({"node": wave_node, "mat": mat, "radius": 0.8})


func _tick_demo_pulses(delta: float) -> void:
	var idx: int = _demo_pulses.size() - 1
	while idx >= 0:
		var p: Dictionary = _demo_pulses[idx]
		var node := p["node"] as MeshInstance3D
		var r: float = float(p["radius"]) + 7.2 * delta
		p["radius"] = r
		node.scale = Vector3(r, r, 1.0)
		var mat := p["mat"] as StandardMaterial3D
		mat.albedo_color.a = clampf(0.75 * (1.0 - r / 6.8), 0.0, 0.75)
		if r >= 6.8:
			node.queue_free()
			_demo_pulses.remove_at(idx)
		else:
			_demo_pulses[idx] = p
		idx -= 1


func _on_dock_charge_started(dock_idx: int) -> void:
	_active_dock_idx = dock_idx
	if dock_idx >= 0 and dock_idx < _dock_nodes.size():
		_dock_nodes[dock_idx].add_to_group(&"swallow_targets")
	_show_toast("◉ 充电坞蓄能中！[LB] 吞火花镖反吐熄灭它（顺导线反噬 4 HP）！", Color(1.0, 0.72, 0.22))


func _on_dock_charge_progress(dock_idx: int, ratio: float) -> void:
	if dock_idx >= 0 and dock_idx < _dock_progress_rings.size():
		var ring := _dock_progress_rings[dock_idx]
		ring.visible = true
		var s: float = lerpf(0.55, 1.85, ratio)
		ring.scale = Vector3(s, s, 1.0)


func _on_dock_charge_completed(dock_idx: int, world_pos: Vector3) -> void:
	_clear_dock_active(dock_idx)
	_spawn_ring_wave(world_pos)
	if audio_chime != null:
		audio_chime.play_cannon_fire()
	_show_toast("◉ 坞释放不可弹反电浪！快跳/失重躲开（下次先吞镖灭坞）！", Color(1.0, 0.42, 0.16))


func _on_dock_charge_cancelled(dock_idx: int) -> void:
	_clear_dock_active(dock_idx)


func _clear_dock_active(dock_idx: int) -> void:
	if dock_idx >= 0 and dock_idx < _dock_nodes.size():
		if _dock_nodes[dock_idx].is_in_group(&"swallow_targets"):
			_dock_nodes[dock_idx].remove_from_group(&"swallow_targets")
		if dock_idx < _dock_progress_rings.size():
			_dock_progress_rings[dock_idx].visible = false
	if _active_dock_idx == dock_idx:
		_active_dock_idx = -1


## 检测玩家反吐的吞镖光弹是否击中正在充能的 ◉ 坞
func _check_swallow_shots_vs_docks() -> void:
	if _active_dock_idx < 0 or _active_dock_idx >= _dock_nodes.size():
		return
	var dock_pos := _dock_nodes[_active_dock_idx].global_position
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if not (node is EnemyProjectile) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var proj := node as EnemyProjectile
		if not proj.is_player_reflected:
			continue
		var dist: float = Vector2(proj.global_position.x - dock_pos.x, proj.global_position.y - dock_pos.y).length()
		if dist <= DOCK_EXTINGUISH_RADIUS:
			proj.queue_free()
			extinguish_charging_dock()
			return


func extinguish_charging_dock() -> bool:
	if _active_dock_idx < 0:
		return false
	var d_pos := _dock_nodes[_active_dock_idx].global_position
	dock_extinguish_count += 1
	_spawn_spark_burst(d_pos, 16, Color(0.42, 0.96, 1.0))
	if boss != null and is_instance_valid(boss):
		_spawn_spark_burst(boss.global_position, 10, Color(1.0, 0.88, 0.34))
	if audio_chime != null:
		audio_chime.play_parry_ding()
	if boss != null:
		boss.cancel_active_dock_charge(true)
	_show_toast("✓ 熄灭充电坞！中断电浪并顺导线反噬 Boss -4 HP！", Color(0.42, 0.98, 0.72))
	return true


## D-87：环道电浪明确设为不可弹反（暗朱红+熔橙双环辨识，仅能跳躲/位移/提前灭坞！）
func _spawn_ring_wave(origin: Vector3) -> void:
	ring_wave_spawn_count += 1
	var wave_root := Node3D.new()
	var outer_t := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.95
	torus.outer_radius = 1.01
	torus.rings = 40
	torus.ring_segments = 10
	outer_t.mesh = torus
	outer_t.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.95, 0.24, 0.14, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.28, 0.10)
	mat.emission_energy_multiplier = 2.8
	outer_t.set_surface_override_material(0, mat)
	wave_root.add_child(outer_t)

	var inner_t := MeshInstance3D.new()
	var i_torus := TorusMesh.new()
	i_torus.inner_radius = 0.91
	i_torus.outer_radius = 0.95
	i_torus.rings = 40
	i_torus.ring_segments = 8
	inner_t.mesh = i_torus
	inner_t.rotation.x = PI * 0.5
	var i_mat := StandardMaterial3D.new()
	i_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	i_mat.albedo_color = Color(0.32, 0.06, 0.04, 0.88)
	inner_t.set_surface_override_material(0, i_mat)
	wave_root.add_child(inner_t)

	ring_parts_root.add_child(wave_root)
	wave_root.global_position = Vector3(origin.x, origin.y, 0.25)
	_ring_waves.append({"node": wave_root, "mat": mat, "inner_mat": i_mat, "origin": origin, "radius": 0.8, "hit_player": false, "can_parry": false})


func _tick_ring_waves(delta: float) -> void:
	var idx: int = _ring_waves.size() - 1
	while idx >= 0:
		var w: Dictionary = _ring_waves[idx]
		var node := w["node"] as Node3D
		var r: float = float(w["radius"]) + 8.6 * delta
		w["radius"] = r
		node.scale = Vector3(r, r, 1.0)
		var alpha_val: float = clampf(1.0 - r / 10.5, 0.0, 0.92)
		(w["mat"] as StandardMaterial3D).albedo_color.a = alpha_val
		(w["inner_mat"] as StandardMaterial3D).albedo_color.a = alpha_val * 0.85
		if not bool(w["hit_player"]) and player != null and is_instance_valid(player):
			var p_dist: float = Vector2(player.global_position.x - (w["origin"] as Vector3).x, player.global_position.y - (w["origin"] as Vector3).y).length()
			if absf(p_dist - r) <= 0.42:
				w["hit_player"] = true
				# D-87：环道电浪不可弹反、不送免费爆槽！
				player.take_damage(1, Vector3(0.0, 0.5, 0.0), &"ring_wave")
		if r >= 10.5:
			node.queue_free()
			_ring_waves.remove_at(idx)
		else:
			_ring_waves[idx] = w
		idx -= 1


## ── 6. 中心 0.0g 玻璃井轻量预警扫电（防玩家无限挂机中轴井） ──
func _tick_core_spark(delta: float) -> void:
	if boss == null or boss.is_defeated or boss.state == BossRingCar.CarState.OPENING_DEMO:
		core_spark_active = false
		if _core_spark_bar != null:
			_core_spark_bar.visible = false
		return
	if _core_spark_active_left > 0.0:
		_core_spark_active_left -= delta
		core_spark_active = true
		_core_spark_angle += delta * 2.8
		if _core_spark_bar != null:
			_core_spark_bar.visible = true
			_core_spark_bar.rotation.z = _core_spark_angle
			_core_spark_bar.scale = Vector3(CORE_WELL_RADIUS * 1.9, 0.22, 1.0)
			if _core_spark_mat != null:
				_core_spark_mat.albedo_color = Color(1.0, 0.82, 0.24, 0.92)
				_core_spark_mat.emission = Color(1.0, 0.62, 0.14)
				_core_spark_mat.emission_energy_multiplier = 3.2
		# 轻量扫电判定：仅位于中心井内且碰触旋转电针才轻擦 1 HP
		if player != null and is_instance_valid(player):
			var p := Vector2(player.global_position.x, player.global_position.y)
			if p.length() < CORE_WELL_RADIUS - 0.15:
				var line_dir := Vector2(cos(_core_spark_angle), sin(_core_spark_angle))
				var perp: float = absf(p.x * (-line_dir.y) + p.y * line_dir.x)
				if perp <= 0.34:
					player.take_damage(1, Vector3(-line_dir.y, line_dir.x, 0.0), &"core_spark")
		if _core_spark_active_left <= 0.0:
			core_spark_active = false
			_core_spark_timer = CORE_SPARK_INTERVAL
			if _core_spark_bar != null:
				_core_spark_bar.visible = false
	elif _core_spark_windup_left > 0.0:
		_core_spark_windup_left -= delta
		if _core_spark_bar != null:
			_core_spark_bar.visible = true
			_core_spark_bar.rotation.z = _core_spark_angle
			_core_spark_bar.scale = Vector3(CORE_WELL_RADIUS * 1.9, 0.08, 1.0)
			if _core_spark_mat != null:
				_core_spark_mat.albedo_color = Color(1.0, 0.92, 0.56, 0.52)
				_core_spark_mat.emission = Color(1.0, 0.82, 0.32)
				_core_spark_mat.emission_energy_multiplier = 1.4
		if _core_spark_windup_left <= 0.0:
			_core_spark_active_left = CORE_SPARK_ACTIVE
	else:
		_core_spark_timer -= delta
		if _core_spark_timer <= 0.0:
			_core_spark_angle = randf_range(0.0, PI)
			_core_spark_windup_left = CORE_SPARK_WINDUP


## ── 7. 脆墙捷径自动再生 ──
func _tick_brittle_regen(delta: float) -> void:
	for entry in _brittle_plates:
		var wall := entry["wall"] as WallSurface
		if wall == null:
			continue
		if wall.is_broken:
			entry["timer"] = float(entry["timer"]) + delta
			if float(entry["timer"]) >= BRITTLE_REGEN_DELAY:
				entry["timer"] = 0.0
				wall.reset_surface()
		else:
			entry["timer"] = 0.0


## ── 8. Boss 阶段 / 重置 / 胜利回调 ──
func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase == 2:
		arena_all_zero_g = true
		p2_bridge_shield_active = true
		_set_inner_bridge_shield_visuals(true)
		_on_demo_pulse_requested(Vector3.ZERO)
		if player != null:
			player.gravity_strength = 0.0
			player.gravity_dir = Vector3.ZERO
		if world_env != null and world_env.environment != null:
			world_env.environment.background_color = _p2_bg_color
		if _core_glass_mat != null:
			_core_glass_mat.emission_energy_multiplier = 1.15
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	_refresh_boss_hud()
	_spawn_spark_burst(Vector3(0.0, -9.6, 0.5), 22, Color(0.32, 0.98, 0.62))
	_show_toast("✓ 胜利！司辰轮廊车温柔停靠 6 点钟 · 翠眸休眠（按 R 再战）", Color(0.46, 0.98, 0.68))


func reset_fight() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	chamber_gravity_g = 1.0
	chamber_in_vacuum = false
	arena_all_zero_g = false
	p2_bridge_shield_active = false
	_set_inner_bridge_shield_visuals(false)
	player_in_core_well = false
	inner_ring_angle_deg = 0.0
	inner_ring_rotating = false
	inner_ring_rotate_cd = 0.0
	inner_ring_step_count = 0
	dock_extinguish_count = 0
	ring_wave_spawn_count = 0
	demo_pulse_spawn_count = 0
	lt_lock_trigger_count = 0
	core_spark_active = false
	_topple_puff_timer = 0.0
	_core_spark_timer = 3.2
	_core_spark_windup_left = 0.0
	_core_spark_active_left = 0.0
	if _core_spark_bar != null:
		_core_spark_bar.visible = false
	if _inner_ring_root != null:
		_inner_ring_root.rotation.z = 0.0
	if _gold_arrow_root != null:
		_gold_arrow_root.visible = false
	if world_env != null and world_env.environment != null:
		world_env.environment.background_color = _base_bg_color
	if _core_glass_mat != null:
		_core_glass_mat.emission_energy_multiplier = 0.55

	for i in range(DOCK_COUNT):
		_clear_dock_active(i)
	for entry in _brittle_plates:
		entry["timer"] = 0.0
		var w := entry["wall"] as WallSurface
		if w != null:
			w.reset_surface()
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(node):
			node.queue_free()
	for w in _ring_waves:
		if is_instance_valid(w["node"]):
			(w["node"] as Node).queue_free()
	_ring_waves.clear()
	for p in _demo_pulses:
		if is_instance_valid(p["node"]):
			(p["node"] as Node).queue_free()
	_demo_pulses.clear()

	if player != null:
		_suppress_lt_detect = true
		player.overcharge_energy = 0.0
		player.reset_for_playground(PLAYER_START_POS)
		player.gravity_strength = NORMAL_GRAVITY
		player.gravity_dir = Vector3(0.0, -1.0, 0.0)
		player.set_in_vacuum(false)
		_last_player_overcharge = player.overcharge_energy
		_suppress_lt_detect = false

	if boss != null:
		boss.reset_boss()
		boss.wake_up()
		_boss_prev_pos = Vector2(boss.global_position.x, boss.global_position.y)

	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重置：08 · 双环飞车 Boss（96 / 96 HP）", Color(0.88, 0.94, 1.0))


## ── 9. 程序化精确建造同心双环剖视枢纽舱 ──
func _build_backdrop_and_rails() -> void:
	var back_mat := StandardMaterial3D.new()
	back_mat.albedo_color = Color(0.06, 0.09, 0.13)
	back_mat.roughness = 0.90
	var back := MeshInstance3D.new()
	var b_mesh := BoxMesh.new()
	b_mesh.size = Vector3(54.0, 38.0, 0.5)
	back.mesh = b_mesh
	back.position = Vector3(0.0, 0.0, -3.6)
	back.set_surface_override_material(0, back_mat)
	arena_root.add_child(back)

	# 外环巡行黄铜导轨装饰环（R = 10.6m）
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.46, 0.36, 0.18)
	rail_mat.metallic = 0.78
	rail_mat.roughness = 0.35
	rail_mat.emission_enabled = true
	rail_mat.emission = Color(0.55, 0.40, 0.14)
	rail_mat.emission_energy_multiplier = 0.25
	var outer_rail := MeshInstance3D.new()
	var r_mesh := TorusMesh.new()
	r_mesh.inner_radius = 10.48
	r_mesh.outer_radius = 10.72
	r_mesh.rings = 64
	r_mesh.ring_segments = 10
	outer_rail.mesh = r_mesh
	outer_rail.rotation.x = PI * 0.5
	outer_rail.position.z = -0.65
	outer_rail.set_surface_override_material(0, rail_mat)
	arena_root.add_child(outer_rail)

	# 8 条辐射结构辐条（视觉锚定同心双环）
	var spoke_mat := StandardMaterial3D.new()
	spoke_mat.albedo_color = Color(0.14, 0.19, 0.24)
	spoke_mat.metallic = 0.55
	spoke_mat.roughness = 0.55
	for i in range(4):
		var spoke := MeshInstance3D.new()
		var s_mesh := BoxMesh.new()
		s_mesh.size = Vector3(OUTER_RING_RADIUS * 2.0, 0.36, 0.35)
		spoke.mesh = s_mesh
		spoke.position.z = -1.6
		spoke.rotation.z = float(i) * PI * 0.25
		spoke.set_surface_override_material(0, spoke_mat)
		arena_root.add_child(spoke)

	# 4 枚外环 45° 换向撞栓地标（直观解释每完成 3 坞换向转桥）
	var pin_mat := StandardMaterial3D.new()
	pin_mat.albedo_color = Color(0.95, 0.72, 0.24)
	pin_mat.emission_enabled = true
	pin_mat.emission = Color(1.0, 0.64, 0.16)
	pin_mat.emission_energy_multiplier = 1.2
	for i in range(4):
		var pa: float = deg_to_rad(45.0 + float(i) * 90.0)
		var pin := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.18
		pm.bottom_radius = 0.26
		pm.height = 0.62
		pin.mesh = pm
		pin.rotation.x = PI * 0.5
		pin.position = Vector3(cos(pa) * 10.6, sin(pa) * 10.6, -0.35)
		pin.set_surface_override_material(0, pin_mat)
		arena_root.add_child(pin)


func _build_outer_ring() -> void:
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.16, 0.20, 0.25)
	wall_mat.metallic = 0.48
	wall_mat.roughness = 0.56
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.76, 0.58, 0.24)
	trim_mat.metallic = 0.76
	trim_mat.roughness = 0.32

	var center_r: float = OUTER_RING_RADIUS + OUTER_RING_THICKNESS * 0.5
	var seg_w: float = 2.0 * center_r * tan(PI / float(OUTER_SEGMENTS)) * 1.10
	for i in range(OUTER_SEGMENTS):
		var ang: float = float(i) * TAU / float(OUTER_SEGMENTS)
		var seg := WallSurface.new()
		seg.name = "OuterSeg_%02d" % i
		seg.surface_kind = WallSurface.SurfaceKind.SOLID
		seg.add_to_group(&"outer_ring_segments")
		seg.position = Vector3(cos(ang) * center_r, sin(ang) * center_r, 0.0)
		seg.rotation.z = ang + PI * 0.5

		var col := CollisionShape3D.new()
		var box_s := BoxShape3D.new()
		box_s.size = Vector3(seg_w, OUTER_RING_THICKNESS, 3.6)
		col.shape = box_s
		seg.add_child(col)

		var mesh := MeshInstance3D.new()
		var box_m := BoxMesh.new()
		box_m.size = Vector3(seg_w, OUTER_RING_THICKNESS, 3.0)
		mesh.mesh = box_m
		mesh.set_surface_override_material(0, trim_mat if i % 6 == 0 else wall_mat)
		seg.add_child(mesh)
		arena_root.add_child(seg)


## 无磁环攀爬短阶梯（左右 y = -7.5..+7.5，2.5m 一级，单跳必达！）
func _build_climb_ladders() -> void:
	var step_mat := StandardMaterial3D.new()
	step_mat.albedo_color = Color(0.78, 0.62, 0.30)
	step_mat.metallic = 0.65
	step_mat.roughness = 0.36
	for side_idx in range(2):
		var sign_x: float = -1.0 if side_idx == 0 else 1.0
		for i in range(LADDER_Y_LEVELS.size()):
			var ly: float = LADDER_Y_LEVELS[i]
			var wall_x: float = sqrt(maxf(1.0, OUTER_RING_RADIUS * OUTER_RING_RADIUS - ly * ly))
			var lx: float = sign_x * (wall_x - 0.85)
			var step := WallSurface.new()
			step.name = "ClimbStep_%s_%d" % ["L" if sign_x < 0.0 else "R", i]
			step.surface_kind = WallSurface.SurfaceKind.SOLID
			step.add_to_group(&"climb_ladders")
			step.position = Vector3(lx, ly, 0.0)

			var col := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(1.65, 0.24, 2.8)
			col.shape = bs
			step.add_child(col)

			var mesh := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.65, 0.24, 2.2)
			mesh.mesh = bm
			mesh.set_surface_override_material(0, step_mat)
			step.add_child(mesh)
			arena_root.add_child(step)


## 4 座发光 ◉ 充电坞（12 / 3 / 6 / 9 点钟）
func _build_charging_docks() -> void:
	_dock_nodes.clear()
	_dock_mats.clear()
	_dock_progress_rings.clear()
	for i in range(DOCK_COUNT):
		var ang: float = DOCK_ANGLES[i]
		var dock := Node3D.new()
		dock.name = "ChargingDock_%d" % i
		dock.add_to_group(&"charging_docks")
		dock.position = Vector3(cos(ang) * 11.4, sin(ang) * 11.4, 0.1)

		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.68, 0.20)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.62, 0.14)
		mat.emission_energy_multiplier = 0.8

		var outer := MeshInstance3D.new()
		var t_mesh := TorusMesh.new()
		t_mesh.inner_radius = 0.44
		t_mesh.outer_radius = 0.66
		t_mesh.rings = 24
		t_mesh.ring_segments = 10
		outer.mesh = t_mesh
		outer.rotation.x = PI * 0.5
		outer.set_surface_override_material(0, mat)
		dock.add_child(outer)

		var core := MeshInstance3D.new()
		var s_mesh := SphereMesh.new()
		s_mesh.radius = 0.28
		s_mesh.height = 0.56
		core.mesh = s_mesh
		core.set_surface_override_material(0, mat)
		dock.add_child(core)

		var prog := MeshInstance3D.new()
		var p_torus := TorusMesh.new()
		p_torus.inner_radius = 0.72
		p_torus.outer_radius = 0.88
		p_torus.rings = 24
		p_torus.ring_segments = 8
		prog.mesh = p_torus
		prog.rotation.x = PI * 0.5
		var p_mat := StandardMaterial3D.new()
		p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		p_mat.albedo_color = Color(1.0, 0.90, 0.30, 0.85)
		p_mat.emission_enabled = true
		p_mat.emission = Color(1.0, 0.76, 0.18)
		p_mat.emission_energy_multiplier = 2.8
		prog.set_surface_override_material(0, p_mat)
		prog.visible = false
		dock.add_child(prog)

		ring_parts_root.add_child(dock)
		_dock_nodes.append(dock)
		_dock_mats.append(mat)
		_dock_progress_rings.append(prog)


## 4 段 55° 内环钢桥 + 35° 大豁口 + 0.8s 旋转金色指引箭头
func _build_inner_ring_bridges() -> void:
	_inner_ring_root = Node3D.new()
	_inner_ring_root.name = "InnerRingRoot"
	ring_parts_root.add_child(_inner_ring_root)

	var amber_mat := StandardMaterial3D.new()
	amber_mat.albedo_color = Color(0.86, 0.66, 0.24)
	amber_mat.metallic = 0.78
	amber_mat.roughness = 0.30
	amber_mat.emission_enabled = true
	amber_mat.emission = Color(0.92, 0.64, 0.18)
	amber_mat.emission_energy_multiplier = 0.32

	var cyan_mat := StandardMaterial3D.new()
	cyan_mat.albedo_color = Color(0.28, 0.56, 0.64)
	cyan_mat.metallic = 0.68
	cyan_mat.roughness = 0.36
	cyan_mat.emission_enabled = true
	cyan_mat.emission = Color(0.24, 0.82, 0.92)
	cyan_mat.emission_energy_multiplier = 0.28

	_bridge_shield_mats = [amber_mat, cyan_mat]
	_bridge_base_mats = [
		{"albedo": amber_mat.albedo_color, "emission": amber_mat.emission, "energy": amber_mat.emission_energy_multiplier},
		{"albedo": cyan_mat.albedo_color, "emission": cyan_mat.emission, "energy": cyan_mat.emission_energy_multiplier},
	]

	var sub_deg: float = INNER_BRIDGE_ARC_DEG / float(INNER_BRIDGE_SUBSEGS)
	var sub_w: float = 2.0 * INNER_RING_RADIUS * tan(deg_to_rad(sub_deg * 0.5)) * 1.06
	for b_idx in range(INNER_BRIDGE_COUNT):
		var bridge_grp := Node3D.new()
		bridge_grp.name = "InnerBridge_%d" % b_idx
		bridge_grp.add_to_group(&"inner_ring_bridges")
		var base_deg: float = float(b_idx) * 90.0
		var use_mat: StandardMaterial3D = amber_mat if b_idx % 2 == 0 else cyan_mat
		for s_idx in range(INNER_BRIDGE_SUBSEGS):
			var local_deg: float = base_deg - INNER_BRIDGE_ARC_DEG * 0.5 + (float(s_idx) + 0.5) * sub_deg
			var ang: float = deg_to_rad(local_deg)
			var seg := WallSurface.new()
			seg.surface_kind = WallSurface.SurfaceKind.SOLID
			seg.position = Vector3(cos(ang) * INNER_RING_RADIUS, sin(ang) * INNER_RING_RADIUS, 0.0)
			seg.rotation.z = ang + PI * 0.5

			var col := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(sub_w, INNER_BRIDGE_THICKNESS, 3.2)
			col.shape = bs
			seg.add_child(col)

			var mesh := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(sub_w, INNER_BRIDGE_THICKNESS, 2.5)
			mesh.mesh = bm
			mesh.set_surface_override_material(0, use_mat)
			seg.add_child(mesh)
			bridge_grp.add_child(seg)
		_inner_ring_root.add_child(bridge_grp)

	# 0.8s 旋转金色箭头指引环
	_gold_arrow_root = Node3D.new()
	_gold_arrow_root.name = "GoldRotateArrows"
	_gold_arrow_root.visible = false
	ring_parts_root.add_child(_gold_arrow_root)
	_gold_arrow_mat = StandardMaterial3D.new()
	_gold_arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_gold_arrow_mat.albedo_color = Color(1.0, 0.90, 0.28, 0.92)
	_gold_arrow_mat.emission_enabled = true
	_gold_arrow_mat.emission = Color(1.0, 0.82, 0.22)
	_gold_arrow_mat.emission_energy_multiplier = 2.6
	for i in range(4):
		var a_deg: float = float(i) * 90.0 + 45.0
		var a_rad: float = deg_to_rad(a_deg)
		var arrow := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.42
		cone.height = 1.05
		arrow.mesh = cone
		arrow.position = Vector3(cos(a_rad) * (INNER_RING_RADIUS + 0.82), sin(a_rad) * (INNER_RING_RADIUS + 0.82), 0.55)
		arrow.rotation.z = a_rad # 指向逆时针切线方向
		arrow.set_surface_override_material(0, _gold_arrow_mat)
		_gold_arrow_root.add_child(arrow)


## 中心 0.0g 水青透明玻璃井（r = 3.8m）+ 轻量预警扫电针
func _build_core_well() -> void:
	var core_disk := MeshInstance3D.new()
	core_disk.name = "ZeroGCoreWell"
	var cyl := CylinderMesh.new()
	cyl.top_radius = CORE_WELL_RADIUS
	cyl.bottom_radius = CORE_WELL_RADIUS
	cyl.height = 0.35
	cyl.radial_segments = 40
	core_disk.mesh = cyl
	core_disk.rotation.x = PI * 0.5
	core_disk.position = Vector3(0.0, 0.0, -1.2)
	_core_glass_mat = StandardMaterial3D.new()
	_core_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_core_glass_mat.albedo_color = Color(0.24, 0.86, 0.96, 0.22)
	_core_glass_mat.emission_enabled = true
	_core_glass_mat.emission = Color(0.20, 0.82, 0.96)
	_core_glass_mat.emission_energy_multiplier = 0.55
	core_disk.set_surface_override_material(0, _core_glass_mat)
	ring_parts_root.add_child(core_disk)

	var core_rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = CORE_WELL_RADIUS - 0.14
	torus.outer_radius = CORE_WELL_RADIUS + 0.06
	torus.rings = 48
	torus.ring_segments = 10
	core_rim.mesh = torus
	core_rim.rotation.x = PI * 0.5
	core_rim.position.z = -0.35
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.36, 0.94, 1.0)
	rim_mat.emission_enabled = true
	rim_mat.emission = Color(0.32, 0.92, 1.0)
	rim_mat.emission_energy_multiplier = 1.4
	core_rim.set_surface_override_material(0, rim_mat)
	ring_parts_root.add_child(core_rim)

	var core_lbl := Label3D.new()
	core_lbl.text = "0.0g 核心井"
	core_lbl.position = Vector3(0.0, 0.0, -0.45)
	core_lbl.font_size = 30
	core_lbl.pixel_size = 0.014
	core_lbl.modulate = Color(0.54, 0.96, 1.0, 0.82)
	core_lbl.outline_size = 5
	core_lbl.outline_modulate = Color(0.03, 0.08, 0.12, 0.9)
	ring_parts_root.add_child(core_lbl)

	# 周期性轻量扫电针
	_core_spark_bar = MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(1.0, 1.0, 0.10)
	_core_spark_bar.mesh = b
	_core_spark_bar.position = Vector3(0.0, 0.0, 0.35)
	_core_spark_mat = StandardMaterial3D.new()
	_core_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_core_spark_mat.albedo_color = Color(1.0, 0.86, 0.32, 0.6)
	_core_spark_mat.emission_enabled = true
	_core_spark_mat.emission = Color(1.0, 0.72, 0.22)
	_core_spark_mat.emission_energy_multiplier = 2.0
	_core_spark_bar.set_surface_override_material(0, _core_spark_mat)
	_core_spark_bar.visible = false
	ring_parts_root.add_child(_core_spark_bar)


## 2 块可选 BRITTLE 捷径脆板（B+RB 击碎并自动再生！）
func _build_brittle_shortcuts() -> void:
	_brittle_plates.clear()
	var positions: Array[Vector3] = [Vector3(-6.8, 5.8, 0.0), Vector3(6.8, 5.8, 0.0)]
	var b_mat := StandardMaterial3D.new()
	b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b_mat.albedo_color = Color(0.92, 0.96, 0.98, 0.84)
	b_mat.emission_enabled = true
	b_mat.emission = Color(0.72, 0.88, 0.96)
	b_mat.emission_energy_multiplier = 0.45
	for i in range(positions.size()):
		var wall := WallSurface.new()
		wall.name = "BrittleShortcut_%d" % i
		wall.surface_kind = WallSurface.SurfaceKind.BRITTLE
		wall.position = positions[i]
		wall.rotation.z = deg_to_rad(38.0 if i == 0 else -38.0)

		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.4, 0.48, 2.8)
		col.shape = bs
		wall.add_child(col)

		var vis_root := Node3D.new()
		vis_root.name = "VisualRoot"
		wall.add_child(vis_root)

		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.4, 0.48, 2.2)
		mesh.mesh = bm
		mesh.set_surface_override_material(0, b_mat)
		vis_root.add_child(mesh)

		ring_parts_root.add_child(wall)
		_brittle_plates.append({"wall": wall, "timer": 0.0})


## 4 个沿 35° 豁口对齐的黄铜 GrappleAnchor 辐条吊环（RT）
func _build_grapple_spokes() -> void:
	for i in range(4):
		var ang: float = deg_to_rad(45.0 + float(i) * 90.0)
		var anchor := GrappleAnchor.new()
		anchor.name = "SpokeAnchor_%d" % i
		anchor.position = Vector3(cos(ang) * 8.85, sin(ang) * 8.85, 0.0)
		ring_parts_root.add_child(anchor)


func _update_dock_visuals() -> void:
	for i in range(_dock_mats.size()):
		var mat := _dock_mats[i]
		if i == _active_dock_idx:
			mat.albedo_color = Color(1.0, 0.92, 0.36)
			mat.emission = Color(1.0, 0.72, 0.16)
			mat.emission_energy_multiplier = 2.6 + sin(_anim_time * 18.0) * 0.9
		else:
			mat.albedo_color = Color(0.82, 0.60, 0.22)
			mat.emission = Color(0.95, 0.60, 0.16)
			mat.emission_energy_multiplier = 0.75


func _set_inner_bridge_shield_visuals(active: bool) -> void:
	for i in range(_bridge_shield_mats.size()):
		var mat := _bridge_shield_mats[i]
		if active:
			mat.albedo_color = Color(0.32, 0.92, 1.0)
			mat.emission = Color(0.24, 0.95, 1.0)
			mat.emission_energy_multiplier = 1.65
		elif i < _bridge_base_mats.size():
			var base: Dictionary = _bridge_base_mats[i]
			mat.albedo_color = base["albedo"] as Color
			mat.emission = base["emission"] as Color
			mat.emission_energy_multiplier = float(base["energy"])


func _tick_topple_puffs(delta: float) -> void:
	if boss == null or boss.is_defeated or boss.state != BossRingCar.CarState.TOPPLED_STUN:
		_topple_puff_timer = 0.0
		return
	_topple_puff_timer -= delta
	if _topple_puff_timer <= 0.0:
		_topple_puff_timer = 0.22
		_spawn_spark_burst(boss.global_position + Vector3(0.0, 0.55, 0.2), 3, Color(1.0, 0.84, 0.28))


func _spawn_spark_burst(origin: Vector3, count: int, color: Color) -> void:
	for _i in range(count):
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.14, 0.14, 0.14)
		sp.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 2.8
		sp.set_surface_override_material(0, mat)
		ring_parts_root.add_child(sp)
		sp.global_position = Vector3(origin.x, origin.y, 0.55)
		var ang: float = randf_range(0.0, TAU)
		var spd: float = randf_range(4.0, 11.5)
		_sparks.append({"node": sp, "vel": Vector3(cos(ang) * spd, sin(ang) * spd, 0.0), "life": randf_range(0.24, 0.48)})


func _tick_sparks(delta: float) -> void:
	var idx: int = _sparks.size() - 1
	while idx >= 0:
		var s: Dictionary = _sparks[idx]
		var node := s["node"] as MeshInstance3D
		var life: float = float(s["life"]) - delta
		s["life"] = life
		node.global_position += (s["vel"] as Vector3) * delta
		node.scale = Vector3.ONE * clampf(life * 2.5, 0.0, 1.0)
		if life <= 0.0:
			node.queue_free()
			_sparks.remove_at(idx)
		else:
			_sparks[idx] = s
		idx -= 1


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	var base := Vector3(0.0, -1.4, 37.0)
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var fade: float = _shake_timer / maxf(0.01, _shake_duration)
		var mag: float = _shake_strength * fade
		camera.position = base + Vector3(randf_range(-mag, mag), randf_range(-mag, mag), 0.0)
	else:
		camera.position = base


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or (player != null and player.has_swallowed_projectile):
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_active = false
	if player == null or not player.has_swallowed_projectile:
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(0.92, 0.96, 1.0, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.72, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


## ── 10. HUD 刷新 ──
func _build_hp_pips() -> void:
	if hp_row == null:
		return
	for child in hp_row.get_children():
		child.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 13)
		pip.color = Color(0.35, 0.95, 1.0)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_player_hud() -> void:
	if player == null:
		return
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.92, 0.35, 0.26) if i < player.hp else Color(0.22, 0.25, 0.32, 0.7)
	if energy_bar != null:
		energy_bar.max_value = maxf(1.0, player.max_normal_energy)
		energy_bar.value = player.normal_energy
	if energy_label != null:
		energy_label.text = "%d" % int(roundf(player.normal_energy))
	if overcharge_text != null:
		overcharge_text.text = "爆槽 %.1f / %d" % [player.overcharge_energy / 100.0, player.overcharge_max]
	if state_label != null:
		var vac_tag: String = " · 真空" if chamber_in_vacuum else ""
		var g_tag: String = "0.0g 全舱保压" if arena_all_zero_g else ("0.0g 核心井" if player_in_core_well else ("%.1fg 外环" % chamber_gravity_g if chamber_gravity_g >= 0.15 else "0.0g 外环"))
		state_label.text = "状态：%s ｜ 重力：%s%s" % [player.get_state_label_text(), g_tag, vac_tag]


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
			boss_phase_label.text = "✓ 翠眸停靠"
			boss_phase_label.add_theme_color_override("font_color", Color(0.46, 0.98, 0.68))
		elif boss.phase == 2:
			boss_phase_label.text = "P2 · 全环 0.0g"
			boss_phase_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0))
		else:
			boss_phase_label.text = "P1 · 双环增压"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.34))
	if bridge_status_label != null:
		if inner_ring_rotating:
			bridge_status_label.text = "内环钢桥：旋转 90° 中…"
			bridge_status_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.34))
		elif inner_ring_rotate_cd > 0.0:
			bridge_status_label.text = "内环钢桥：CD %.1fs（LT 清零）" % inner_ring_rotate_cd
			bridge_status_label.add_theme_color_override("font_color", Color(0.76, 0.72, 0.56))
		elif p2_bridge_shield_active:
			bridge_status_label.text = "内环磁盾：就绪 [Y 转90° 拦红激光 12伤]"
			bridge_status_label.add_theme_color_override("font_color", Color(0.42, 0.98, 1.0))
		else:
			bridge_status_label.text = "内环钢桥：就绪 [Y 转90°]"
			bridge_status_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0))
	if dock_status_label != null:
		if _active_dock_idx >= 0:
			dock_status_label.text = "充电坞：蓄能中！（LB 吞镖灭坞 -4HP）"
			dock_status_label.add_theme_color_override("font_color", Color(1.0, 0.56, 0.20))
		else:
			dock_status_label.text = "充电坞：4 座待机"
			dock_status_label.add_theme_color_override("font_color", Color(0.90, 0.76, 0.44))
	if boss_state_label != null:
		boss_state_label.text = boss.get_state_display_text()
	if priority_banner_label != null:
		if boss.is_defeated:
			priority_banner_label.text = "✓ 已温柔停靠 6 点钟 · 按 [R] 再战"
			priority_banner_label.add_theme_color_override("font_color", Color(0.46, 0.98, 0.68))
		elif boss.state == BossRingCar.CarState.TOPPLED_STUN:
			priority_banner_label.text = "★ 侧翻硬直中！快冲上去狂按 [X/J] 连斩（3 伤/刀）！"
			priority_banner_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.28))
		elif boss.state == BossRingCar.CarState.OPENING_DEMO:
			priority_banner_label.text = "开场示范：红激光迎头 [B+LB] 截停（13伤）｜ 停坞 [LB] 吞镖灭坞"
			priority_banner_label.add_theme_color_override("font_color", Color(0.48, 0.96, 1.0))
		elif boss.phase == 2:
			priority_banner_label.text = "P2 失重：提前 [Y] 转磁能钢桥拦红激光（12伤）｜ 或 [B+LB] 截停（13伤）"
			priority_banner_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0))
		elif _active_dock_idx >= 0:
			priority_banner_label.text = "优先：按 [LB] 吞火花镖反吐熄灭发光充电坞（断电浪 + 反噬 4 伤）"
			priority_banner_label.add_theme_color_override("font_color", Color(1.0, 0.74, 0.24))
		else:
			priority_banner_label.text = "优先：红激光加速时迎头 [B+LB] 截停（13伤 + 侧翻连斩）｜ 穿核心井抄近道"
			priority_banner_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))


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
