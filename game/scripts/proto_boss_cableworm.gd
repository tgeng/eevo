extends Node3D

## 10 / A6「高压输电检修腔 · 超导检修缆蜈」总控脚本
## 场地：30.0m × 24.0m 酷钢蓝剖面检修腔（X ∈ [-15, 15], Y ∈ [0, 24]）
## - P1：0.2g 低重增压（player.gravity_strength = 6.8, in_vacuum = false）
## - P2（48 HP）：0.0g 失重增压（player.gravity_strength = 0.0, in_vacuum = false，启用 D-76/D-79 360° 水母+急刹！）
## - 2 根甲板黄铜锚柱（RT 抓钩急刹/变向，缆蜈重扑擦过会短暂打滑迸火花！）
## - 浮游青色 ◆ 电容芯（双方竞速抢吃/劈毁）
## - LT 过载短路环（1 格爆槽引爆全场 ◆ 芯，精准 8–10 HP + 1.8s 震晕）
## - P2 断节落地临时 7s 电桩（上限 3 根，0.6s 虚影预警，距主角 >= 3.5m）
## - D-77 高位停运拉闸壁龛（-13.8, 16.5, 0.0），长按 Y 0.8s 返回总菜单

const ARENA_MIN_X: float = -15.0
const ARENA_MAX_X: float = 15.0
const ARENA_MIN_Y: float = 0.0
const ARENA_MAX_Y: float = 24.0

const GRAVITY_P1_LOW: float = 6.8 # 0.2g 低重增压
const GRAVITY_P2_ZERO: float = 0.0 # 0.0g 失重增压

const ANCHOR_PILLARS: Array[Vector2] = [
	Vector2(-7.0, 5.2),
	Vector2(7.0, 5.2),
]

const MAX_ACTIVE_CORES: int = 3
const CORE_RESPAWN_DELAY: float = 4.5
const CORE_DEFAULT_SPAWNS: Array[Vector2] = [
	Vector2(-10.0, 14.2),
	Vector2(0.0, 17.5),
	Vector2(10.0, 13.8),
]

const MAX_HAZARD_PYLONS: int = 3
const PYLON_WARNING_DURATION: float = 0.60
const PYLON_LIVE_DURATION: float = 7.0
const PYLON_MIN_DIST_FROM_PLAYER: float = 3.5
const PYLON_HIT_RADIUS: float = 1.05

const PLAYER_START_POS := Vector3(-8.4, 0.85, 0.0)
const ESCAPE_HOLD_DURATION: float = 0.80
const ESCAPE_LEDGE_POS := Vector2(-13.8, 16.5)

const SWALLOW_CORE_RADIUS: float = 1.25
const SWALLOW_FUSE_RADIUS: float = 1.45


## 浮游 ◆ 电容芯代理（挂入 enemies + swallow_targets；stun_timer=999 保证零碰撞伤！）
class CapacitorCoreProxy:
	extends Node3D

	var controller: Node3D = null
	var core_id: int = -1
	var base_y: float = 12.0
	var stun_timer: float = 999.0
	var is_defeated: bool = false

	func get_hit_center() -> Vector3:
		return global_position

	func get_hit_half_extents() -> Vector2:
		return Vector2(0.95, 0.95)

	func allows_safe_bounce() -> bool:
		return true

	func take_damage(_amount: int, _hit_dir: Vector3 = Vector3.ZERO, _cause_stun: bool = false, _ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
		if is_defeated or controller == null or not is_instance_valid(controller):
			return false
		if String(hit_source).begins_with("ultimate_"):
			return false
		controller.call("_destroy_core_by_player", self, hit_source)
		return true


@onready var camera: Camera3D = $Camera3D
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossCableworm = $BossCableworm
@onready var decor_root: Node3D = $VaultDecor
@onready var parts_root: Node3D = $ArenaParts
@onready var escape_zone: Area3D = $ArenaParts/EscapeZone
@onready var escape_label: Label3D = $ArenaParts/EscapeZone/EscapeText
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
@onready var segment_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/SegmentLabel
@onready var core_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/CoreLabel
@onready var pylon_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/PylonLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton

# 可观测统计（供 HUD 与冒烟测试校验）
var cores_destroyed_by_player: int = 0
var overload_triggers: int = 0
var last_overload_damage: int = 0
var last_overload_cores_detonated: int = 0
var pylons_spawned_total: int = 0
var chamber_gravity: float = GRAVITY_P1_LOW
var chamber_in_vacuum: bool = false

var _cores: Array[CapacitorCoreProxy] = []
var _core_respawn_timer: float = 0.0
var _core_next_id: int = 0
var _pylons: Array[Dictionary] = [] # {node, warn_ring, beam_mesh, pos, warn_left, live_left, is_live, dmg_cd}
var _sparks: Array[Dictionary] = []
var _shock_rings: Array[Dictionary] = []
var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont

var _prev_retry_down: bool = false
var _prev_ultimate_down: bool = false
var _ult_pressed_window: float = 0.0
var _prev_overcharge: float = 0.0
var _prev_normal_energy: float = 100.0
var _overload_cd: float = 0.0
var _player_in_escape_zone: bool = false
var _escape_hold_timer: float = 0.0
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _hitstop_active: bool = false
var _hitstop_gen: int = 0
var _anim_time: float = 0.0
var _base_light_color: Color = Color(0.76, 0.88, 1.0)


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_base_light_color = hall_light.light_color if hall_light != null else Color(0.76, 0.88, 1.0)

	_build_vault_cutaway_decor()
	_build_brass_anchor_pillars()
	_build_hp_pips()
	_apply_cjk_system_font()

	if player != null:
		player.collision_mask = 1
		player.gravity_strength = GRAVITY_P1_LOW
		player.in_vacuum = false
		player.audio_chime = audio_chime
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_show_toast)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if boss != null:
		boss.audio_chime = audio_chime
		boss.setup_arena_refs(player, _get_live_cores_array, ANCHOR_PILLARS)
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.segment_count_changed.connect(_on_segment_count_changed)
		boss.core_eaten.connect(_on_core_eaten_by_boss)
		boss.segments_blasted.connect(_on_segments_blasted)
		boss.boss_feedback.connect(_show_toast)
		boss.camera_shake_requested.connect(_on_camera_shake)
		boss.hitstop_requested.connect(_on_hitstop)
		boss.spark_burst_requested.connect(_spawn_spark_burst)
		boss.overload_requested.connect(trigger_lt_overload)
		boss.defeated_signal.connect(_on_boss_defeated)
		boss.wake_up()

	if escape_zone != null:
		escape_zone.body_entered.connect(_on_escape_entered)
		escape_zone.body_exited.connect(_on_escape_exited)

	if retry_button != null:
		retry_button.pressed.connect(reset_fight)

	if camera != null:
		# 略降相机中心，让地面与底部血条留出宽裕视线余量
		camera.position = Vector3(0.0, 10.9, 36.5)
		camera.rotation = Vector3.ZERO
		camera.fov = 42.0

	_spawn_initial_cores()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("踩黑背弹跳不掉血 · 抢 ◆ 电容芯 · 红激光按 [B+LB] 甩头自咬！", Color(0.46, 0.96, 1.0))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_toast_timer = maxf(0.0, _toast_timer - delta)
	_overload_cd = maxf(0.0, _overload_cd - delta)
	_ult_pressed_window = maxf(0.0, _ult_pressed_window - delta)
	if _toast_timer <= 0.0 and toast_label != null and toast_label.text != "":
		toast_label.text = ""

	# R 秒重打边沿检测
	var r_down: bool = Input.is_physical_key_pressed(KEY_R)
	if r_down and not _prev_retry_down:
		reset_fight()
		_prev_retry_down = r_down
		return
	_prev_retry_down = r_down

	# D-77 高位停运拉闸壁龛：长按 Y 0.8s 撤离（实时显示拉闸进度）
	if _player_in_escape_zone and Input.is_action_pressed(&"chime"):
		_escape_hold_timer += delta
		if escape_label != null:
			var pct: int = clampi(int(roundf((_escape_hold_timer / ESCAPE_HOLD_DURATION) * 100.0)), 0, 100)
			escape_label.text = "停运拉闸中… %d%%" % pct
		if _escape_hold_timer >= ESCAPE_HOLD_DURATION:
			_escape_to_hub()
			return
	else:
		_escape_hold_timer = 0.0
		if escape_label != null and escape_label.text != "按住 Y 停运拉闸":
			escape_label.text = "按住 Y 停运拉闸"

	# D-60 或 B+LB 真时停时冻结舞台，避免误消耗 LT 且确保 360° / ±120° 瞄准绝对稳定
	if _is_any_true_freeze_active():
		_update_camera_shake(delta)
		return

	# 检测玩家 LT 爆槽大招释放（即使 Boss 不在 6.2m 内也引爆全场 ◆ 芯并震晕 1.8s！）
	_detect_player_lt_overload()

	_tick_cores(delta)
	_tick_swallow_shot_hits()
	_tick_pylons(delta)
	_tick_sparks(delta)
	_tick_shock_rings(delta)
	_update_hall_lighting(delta)
	_update_camera_shake(delta)
	_refresh_boss_hud()


func _is_any_true_freeze_active() -> bool:
	var p_freeze: bool = player != null and player.has_swallowed_projectile
	var b_freeze: bool = boss != null and boss.redirect_freeze_active
	return p_freeze or b_freeze


## ── LT 过载短路环（引爆全场 ◆ 芯，精准 8–10 HP + 1.8s 震晕）──
func _detect_player_lt_overload() -> void:
	if player == null:
		return
	var ult_down: bool = Input.is_action_pressed(&"ultimate")
	var just_ult: bool = ult_down and not _prev_ultimate_down
	_prev_ultimate_down = ult_down
	if just_ult or ult_down:
		_ult_pressed_window = 0.25

	var dropped_slot: bool = (_prev_overcharge - player.overcharge_energy) >= 99.0
	# 只过滤“普通蓝从 0 自动弹回 100”的备用电池续命，避免同帧吃 +22 电容球误吞 LT！
	var energy_jumped_up: bool = (player.normal_energy - _prev_normal_energy) >= 75.0
	_prev_overcharge = player.overcharge_energy
	_prev_normal_energy = player.normal_energy

	if dropped_slot and _ult_pressed_window > 0.0 and not energy_jumped_up and _overload_cd <= 0.0:
		_ult_pressed_window = 0.0
		trigger_lt_overload()


func trigger_lt_overload() -> void:
	if _overload_cd > 0.0 or boss == null or boss.is_defeated:
		return
	_overload_cd = 0.30
	overload_triggers += 1

	var detonated: int = 0
	for c in _cores:
		if c != null and is_instance_valid(c) and not c.is_defeated:
			detonated += 1
			_spawn_spark_burst(c.global_position, 14, Color(0.32, 0.96, 1.0))
			_spawn_shock_ring(c.global_position, 5.2, Color(0.32, 0.96, 1.0), 0.38)
			c.is_defeated = true
			c.queue_free()
	_cores.clear()
	_core_respawn_timer = CORE_RESPAWN_DELAY

	var dmg: int = clampi(8 + maxi(0, detonated - 1), 8, 10)
	last_overload_cores_detonated = detonated
	last_overload_damage = dmg

	boss.apply_overload_short_circuit(dmg, 1.8)
	_spawn_shock_ring(boss.global_position, 7.6, Color(0.45, 0.98, 1.0), 0.44)
	if audio_chime != null:
		audio_chime.play_ultimate_blast()
	_on_camera_shake(0.42, 0.24)
	_show_toast("LT 过载短路！引爆 %d 枚 ◆ 电容芯 · -%d HP · 震晕 1.8s！" % [detonated, dmg], Color(0.40, 0.98, 1.0))
	_refresh_boss_hud()


## ── D-85 / D-92 生态挂钩接口（供 RoomEnv 迁移与多周目调舱复用）──
func set_chamber_gravity(g: float) -> void:
	chamber_gravity = maxf(0.0, g)
	if player != null:
		player.gravity_strength = chamber_gravity
	_refresh_boss_hud()


func set_vacuum_mode(vac: bool) -> void:
	chamber_in_vacuum = vac
	if player != null:
		if player.has_method("set_in_vacuum"):
			player.set_in_vacuum(vac)
		else:
			player.in_vacuum = vac
	_refresh_boss_hud()


## ── 1. 构建 30×24m 酷钢蓝检修腔背景结构 ──
func _build_vault_cutaway_decor() -> void:
	if decor_root == null:
		return
	var rib_mat := StandardMaterial3D.new()
	rib_mat.albedo_color = Color(0.11, 0.17, 0.24)
	rib_mat.metallic = 0.62
	rib_mat.roughness = 0.48

	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.16, 0.26, 0.36)
	rail_mat.metallic = 0.56
	rail_mat.roughness = 0.40

	var p_mesh := BoxMesh.new()
	p_mesh.size = Vector3(0.75, 24.0, 0.85)
	for px in [-12.0, -6.0, 0.0, 6.0, 12.0]:
		var p := MeshInstance3D.new()
		p.mesh = p_mesh
		p.position = Vector3(px, 12.0, -3.6)
		p.set_surface_override_material(0, rib_mat)
		decor_root.add_child(p)

	var beam_m := BoxMesh.new()
	beam_m.size = Vector3(30.0, 0.48, 0.55)
	for py in [4.8, 10.6, 16.4, 21.6]:
		var b := MeshInstance3D.new()
		b.mesh = beam_m
		b.position = Vector3(0.0, py, -3.2)
		b.set_surface_override_material(0, rail_mat)
		decor_root.add_child(b)

	# 顶部柔和冷青检修灯带
	var strip_mat := StandardMaterial3D.new()
	strip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	strip_mat.albedo_color = Color(0.28, 0.84, 0.96, 0.85)
	var strip_m := BoxMesh.new()
	strip_m.size = Vector3(6.2, 0.16, 0.24)
	for sx in [-8.0, 0.0, 8.0]:
		var s := MeshInstance3D.new()
		s.mesh = strip_m
		s.position = Vector3(sx, 23.85, -1.2)
		s.set_surface_override_material(0, strip_mat)
		decor_root.add_child(s)


## ── 2. 构建 2 根甲板黄铜锚柱（RT 抓钩急刹 + 令缆蜈扑滑！）──
func _build_brass_anchor_pillars() -> void:
	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.68, 0.26)
	brass_mat.metallic = 0.82
	brass_mat.roughness = 0.26

	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.18, 0.24, 0.30)
	base_mat.metallic = 0.66
	base_mat.roughness = 0.42

	for i in range(ANCHOR_PILLARS.size()):
		var ap: Vector2 = ANCHOR_PILLARS[i]
		var col_root := Node3D.new()
		col_root.name = "BrassAnchorPillar_%d" % i
		col_root.add_to_group(&"brass_anchor_pillars")
		parts_root.add_child(col_root)

		var shaft := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.24
		sm.bottom_radius = 0.32
		sm.height = ap.y
		shaft.mesh = sm
		shaft.position = Vector3(ap.x, ap.y * 0.5, -0.35)
		shaft.set_surface_override_material(0, brass_mat)
		col_root.add_child(shaft)

		var plinth := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(1.25, 0.45, 1.25)
		plinth.mesh = pm
		plinth.position = Vector3(ap.x, 0.225, -0.35)
		plinth.set_surface_override_material(0, base_mat)
		col_root.add_child(plinth)

		var anchor := GrappleAnchor.new()
		anchor.name = "AnchorRing_%d" % i
		anchor.position = Vector3(ap.x, ap.y, 0.0)
		col_root.add_child(anchor)


## ── 3. 浮游青色 ◆ 电容芯管理 ──
func _spawn_initial_cores() -> void:
	_clear_all_cores()
	for pos in CORE_DEFAULT_SPAWNS:
		_spawn_core_at(pos)
	_core_respawn_timer = CORE_RESPAWN_DELAY


func _clear_all_cores() -> void:
	for c in _cores:
		if c != null and is_instance_valid(c):
			c.queue_free()
	_cores.clear()


func _spawn_core_at(pos2: Vector2) -> CapacitorCoreProxy:
	var core := CapacitorCoreProxy.new()
	core.name = "CapacitorCore_%d" % _core_next_id
	core.core_id = _core_next_id
	_core_next_id += 1
	core.controller = self
	core.base_y = pos2.y
	core.position = Vector3(pos2.x, pos2.y, 0.0)
	core.add_to_group(&"enemies")
	core.add_to_group(&"swallow_targets")
	core.add_to_group(&"capacitor_cores")

	var diamond := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(0.95, 0.95, 0.95)
	diamond.mesh = dm
	diamond.rotation = Vector3(0.0, 0.0, PI * 0.25)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.24, 0.94, 1.0)
	dmat.emission_enabled = true
	dmat.emission = Color(0.20, 0.92, 1.0)
	dmat.emission_energy_multiplier = 3.0
	diamond.set_surface_override_material(0, dmat)
	core.add_child(diamond)

	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.72
	rm.outer_radius = 0.84
	ring.mesh = rm
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.45, 0.98, 1.0, 0.65)
	ring.set_surface_override_material(0, rmat)
	core.add_child(ring)

	parts_root.add_child(core)
	_cores.append(core)
	return core


func spawn_core_for_test(pos2: Vector2) -> Node3D:
	return _spawn_core_at(pos2)


func get_live_core_count() -> int:
	var n: int = 0
	for c in _cores:
		if c != null and is_instance_valid(c) and not c.is_defeated:
			n += 1
	return n


func _get_live_cores_array() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for c in _cores:
		if c != null and is_instance_valid(c) and not c.is_defeated:
			out.append(c)
	return out


func _tick_cores(delta: float) -> void:
	var i: int = _cores.size() - 1
	while i >= 0:
		var c: CapacitorCoreProxy = _cores[i]
		if c == null or not is_instance_valid(c) or c.is_defeated:
			_cores.remove_at(i)
		else:
			c.rotation.z = sin(_anim_time * 2.2 + float(c.core_id)) * 0.16
			c.position.y = c.base_y + sin(_anim_time * 2.8 + float(c.core_id) * 1.4) * 0.38
		i -= 1

	if _cores.size() < MAX_ACTIVE_CORES and (boss == null or not boss.is_defeated):
		_core_respawn_timer -= delta
		if _core_respawn_timer <= 0.0:
			_core_respawn_timer = CORE_RESPAWN_DELAY
			_spawn_core_at(_pick_safe_core_spawn())


func _pick_safe_core_spawn() -> Vector2:
	var best_pos := Vector2(0.0, 17.0)
	for _try in range(16):
		var cand := Vector2(randf_range(-11.5, 11.5), randf_range(4.2, 19.5))
		var ok: bool = true
		if boss != null and cand.distance_to(Vector2(boss.global_position.x, boss.global_position.y)) < 5.5:
			ok = false
		if ok:
			for anc in ANCHOR_PILLARS:
				if cand.distance_to(anc) < 2.4:
					ok = false
					break
		if ok:
			for c in _cores:
				if c != null and is_instance_valid(c) and not c.is_defeated and cand.distance_to(Vector2(c.global_position.x, c.global_position.y)) < 2.8:
					ok = false
					break
		if ok:
			return cand
		best_pos = cand
	return best_pos


func _destroy_core_by_player(core: CapacitorCoreProxy, hit_source: StringName) -> void:
	if core.is_defeated:
		return
	core.is_defeated = true
	cores_destroyed_by_player += 1
	_spawn_spark_burst(core.global_position, 12, Color(0.32, 0.96, 1.0))
	if player != null:
		player.collect_energy_orb(22.0)
	var intercepted: bool = boss != null and boss.notify_core_destroyed(core)
	if intercepted:
		_spawn_shock_ring(core.global_position, 4.4, Color(0.32, 0.96, 1.0), 0.34)
	core.queue_free()
	if not intercepted:
		if hit_source == &"swallow_shot":
			_show_toast("吞弹狙碎 ◆ 电容芯！阻止缆蜈变长 +22 蓝量", Color(0.45, 0.98, 1.0))
		else:
			_show_toast("劈碎 ◆ 电容芯！+22 蓝量", Color(0.45, 0.98, 1.0))


func _on_core_eaten_by_boss(core_node: Node3D) -> void:
	if core_node is CapacitorCoreProxy:
		var cp := core_node as CapacitorCoreProxy
		if cp.is_defeated:
			return
		cp.is_defeated = true
		boss.grow_segment(cp.global_position)
		cp.queue_free()


## ── 4. 精确扫检 D-60 反吐电丸命中 ◆ 电容芯 或 琥珀熔断扣 ──
func _tick_swallow_shot_hits() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if not (node is EnemyProjectile) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var proj := node as EnemyProjectile
		if not proj.is_player_reflected:
			continue
		var p_pos := Vector2(proj.global_position.x, proj.global_position.y)

		# 1. 优先命中浮游 ◆ 电容芯
		var hit_done: bool = false
		for c in _cores:
			if c == null or not is_instance_valid(c) or c.is_defeated:
				continue
			if p_pos.distance_to(Vector2(c.global_position.x, c.global_position.y)) <= SWALLOW_CORE_RADIUS:
				_destroy_core_by_player(c, &"swallow_shot")
				if not proj.piercing:
					proj.queue_free()
					hit_done = true
					break
		if hit_done:
			continue

		# 2. 命中琥珀熔断扣 [▓]（4 HP / 已裂 5 HP！）
		if boss != null and not boss.is_defeated:
			for seg_idx in range(1, boss.seg_count - 1):
				if not boss.is_segment_fuse(seg_idx):
					continue
				var sp3: Vector3 = boss.get_segment_world_pos(seg_idx)
				if p_pos.distance_to(Vector2(sp3.x, sp3.y)) <= SWALLOW_FUSE_RADIUS:
					boss.hit_fuse_by_swallow_shot(seg_idx)
					if not proj.piercing:
						proj.queue_free()
					break


## ── 5. P2 断节临时 7s 电桩（上限 3，0.6s 预警，距主角 >= 3.5m）──
func _on_segments_blasted(world_positions: Array[Vector3], _count: int) -> void:
	if boss == null or boss.phase < 2:
		return
	var spawn_p: Vector3 = world_positions[0] if not world_positions.is_empty() else boss.global_position
	spawn_hazard_pylon(Vector2(spawn_p.x, spawn_p.y))


func spawn_hazard_pylon(preferred_pos: Vector2) -> void:
	# 严格上限 3 根：超限淘汰最旧电桩
	while _pylons.size() >= MAX_HAZARD_PYLONS:
		var old_p: Dictionary = _pylons.pop_front()
		var old_node: Node = old_p.get("node") as Node
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()

	var safe_pos: Vector2 = _find_safe_pylon_pos(preferred_pos)
	var root_n := Node3D.new()
	root_n.name = "HazardPylon_%d" % pylons_spawned_total
	root_n.position = Vector3(safe_pos.x, safe_pos.y, 0.0)
	parts_root.add_child(root_n)

	# 0.6s 阴影预警圈
	var warn_ring := MeshInstance3D.new()
	var wm := TorusMesh.new()
	wm.inner_radius = 0.85
	wm.outer_radius = 1.05
	warn_ring.mesh = wm
	warn_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var wmat := StandardMaterial3D.new()
	wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.albedo_color = Color(1.0, 0.42, 0.14, 0.55)
	warn_ring.set_surface_override_material(0, wmat)
	root_n.add_child(warn_ring)

	# 激活后亮起的带电断节桩体
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.34
	bm.bottom_radius = 0.42
	bm.height = 1.75
	beam.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(1.0, 0.62, 0.16)
	bmat.emission_enabled = true
	bmat.emission = Color(1.0, 0.42, 0.10)
	bmat.emission_energy_multiplier = 3.2
	beam.set_surface_override_material(0, bmat)
	beam.visible = false
	root_n.add_child(beam)

	_pylons.append({
		"node": root_n,
		"warn_ring": warn_ring,
		"beam": beam,
		"pos": safe_pos,
		"warn_left": PYLON_WARNING_DURATION,
		"live_left": PYLON_LIVE_DURATION,
		"is_live": false,
		"dmg_cd": 0.0,
	})
	pylons_spawned_total += 1


func _find_safe_pylon_pos(preferred: Vector2) -> Vector2:
	var clamped := Vector2(clampf(preferred.x, -12.0, 12.0), clampf(preferred.y, 2.2, 20.2))
	if _is_pylon_spot_valid(clamped):
		return clamped
	var p2 := Vector2(player.global_position.x, player.global_position.y) if player != null else Vector2.ZERO
	var away: Vector2 = clamped - p2
	if away.length_squared() < 0.01:
		away = Vector2.RIGHT if p2.x < 0.0 else Vector2.LEFT
	var base_ang: float = away.angle()
	for dist in [PYLON_MIN_DIST_FROM_PLAYER + 0.9, PYLON_MIN_DIST_FROM_PLAYER + 3.2, PYLON_MIN_DIST_FROM_PLAYER + 5.8]:
		for step in range(12):
			var ang: float = base_ang + float(step) * (TAU / 12.0)
			var cand := Vector2(
				clampf(p2.x + cos(ang) * dist, -12.0, 12.0),
				clampf(p2.y + sin(ang) * dist, 2.2, 20.2)
			)
			if _is_pylon_spot_valid(cand):
				return cand
	return Vector2(-signf(p2.x if absf(p2.x) > 0.5 else 1.0) * 9.5, 9.0)


func _is_pylon_spot_valid(cand: Vector2) -> bool:
	if player != null and cand.distance_to(Vector2(player.global_position.x, player.global_position.y)) < PYLON_MIN_DIST_FROM_PLAYER:
		return false
	if cand.distance_to(ESCAPE_LEDGE_POS) < 3.2:
		return false
	for anc in ANCHOR_PILLARS:
		if cand.distance_to(anc) < 2.2:
			return false
	for py in _pylons:
		if cand.distance_to(py["pos"] as Vector2) < 2.2:
			return false
	return true


func get_active_pylon_count() -> int:
	return _pylons.size()


func get_pylon_info(idx: int) -> Dictionary:
	if idx < 0 or idx >= _pylons.size():
		return {}
	return _pylons[idx]


func _tick_pylons(delta: float) -> void:
	var i: int = _pylons.size() - 1
	while i >= 0:
		var py: Dictionary = _pylons[i]
		var node: Node3D = py["node"] as Node3D
		if not bool(py["is_live"]):
			py["warn_left"] = float(py["warn_left"]) - delta
			var wr: MeshInstance3D = py["warn_ring"] as MeshInstance3D
			var ratio: float = clampf(float(py["warn_left"]) / PYLON_WARNING_DURATION, 0.0, 1.0)
			if wr != null:
				wr.scale = Vector3.ONE * lerpf(0.65, 1.65, ratio)
			if float(py["warn_left"]) <= 0.0:
				py["is_live"] = true
				if wr != null:
					wr.visible = false
				var bm: MeshInstance3D = py["beam"] as MeshInstance3D
				if bm != null:
					bm.visible = true
				_spawn_spark_burst(Vector3((py["pos"] as Vector2).x, (py["pos"] as Vector2).y, 0.0), 8, Color(1.0, 0.52, 0.14))
		else:
			py["live_left"] = float(py["live_left"]) - delta
			py["dmg_cd"] = maxf(0.0, float(py["dmg_cd"]) - delta)
			if player != null and float(py["dmg_cd"]) <= 0.0:
				var d: float = Vector2(player.global_position.x, player.global_position.y).distance_to(py["pos"] as Vector2)
				if d <= PYLON_HIT_RADIUS:
					if player.current_state == EevoPlayer.MoveState.IRON_JET:
						# B+RB 撞爆电桩：清场 + 返 12 蓝量！
						_spawn_spark_burst(node.global_position, 14, Color(1.0, 0.80, 0.24))
						_spawn_shock_ring(node.global_position, 2.8, Color(1.0, 0.72, 0.20), 0.28)
						player.collect_energy_orb(12.0)
						if audio_chime != null:
							audio_chime.play_iron_clang()
						_show_toast("撞爆临时电桩！+12 蓝量", Color(1.0, 0.82, 0.28))
						node.queue_free()
						_pylons.remove_at(i)
						i -= 1
						continue
					py["dmg_cd"] = 0.8
					player.take_damage(1, Vector3(signf(player.global_position.x - (py["pos"] as Vector2).x), 0.4, 0.0), &"hazard_pylon")
			if float(py["live_left"]) <= 0.0:
				if node != null and is_instance_valid(node):
					node.queue_free()
				_pylons.remove_at(i)
				i -= 1
				continue
		_pylons[i] = py
		i -= 1


func _clear_all_pylons() -> void:
	for py in _pylons:
		var node: Node = py.get("node") as Node
		if node != null and is_instance_valid(node):
			node.queue_free()
	_pylons.clear()


## ── 6. 火花粒子特效 ──
func _spawn_spark_burst(origin: Vector3, count: int, color: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.18, 0.18, 0.18)
	for _i in range(count):
		var m := MeshInstance3D.new()
		m.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = color
		m.set_surface_override_material(0, mat)
		parts_root.add_child(m)
		m.global_position = origin
		var ang: float = randf_range(0.0, TAU)
		var spd: float = randf_range(4.0, 12.5)
		_sparks.append({
			"node": m,
			"mat": mat,
			"vel": Vector3(cos(ang) * spd, sin(ang) * spd, randf_range(-1.5, 1.5)),
			"life": randf_range(0.24, 0.48),
			"max_life": 0.48,
		})


func _tick_sparks(delta: float) -> void:
	var i: int = _sparks.size() - 1
	while i >= 0:
		var sp: Dictionary = _sparks[i]
		var life: float = float(sp["life"]) - delta
		var n: MeshInstance3D = sp["node"] as MeshInstance3D
		if not is_instance_valid(n) or life <= 0.0:
			if is_instance_valid(n):
				n.queue_free()
			_sparks.remove_at(i)
		else:
			var vel: Vector3 = sp["vel"] as Vector3
			n.global_position += vel * delta
			var mat: StandardMaterial3D = sp["mat"] as StandardMaterial3D
			mat.albedo_color.a = clampf(life / float(sp["max_life"]), 0.0, 1.0)
			sp["life"] = life
			_sparks[i] = sp
		i -= 1


func _spawn_shock_ring(origin: Vector3, max_radius: float, color: Color, duration: float = 0.4) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.78
	tm.outer_radius = 1.0
	ring.mesh = tm
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	ring.set_surface_override_material(0, mat)
	parts_root.add_child(ring)
	ring.global_position = Vector3(origin.x, origin.y, 0.28)
	ring.scale = Vector3.ONE * 0.3
	_shock_rings.append({
		"node": ring,
		"mat": mat,
		"max_r": max_radius,
		"life": duration,
		"max_life": duration,
	})


func _tick_shock_rings(delta: float) -> void:
	var i: int = _shock_rings.size() - 1
	while i >= 0:
		var sr: Dictionary = _shock_rings[i]
		var life: float = float(sr["life"]) - delta
		var n: MeshInstance3D = sr["node"] as MeshInstance3D
		if not is_instance_valid(n) or life <= 0.0:
			if is_instance_valid(n):
				n.queue_free()
			_shock_rings.remove_at(i)
		else:
			var t: float = 1.0 - clampf(life / float(sr["max_life"]), 0.0, 1.0)
			var r: float = lerpf(0.35, float(sr["max_r"]), t)
			n.scale = Vector3(r, r, 1.0)
			var mat: StandardMaterial3D = sr["mat"] as StandardMaterial3D
			mat.albedo_color.a = clampf(1.0 - t, 0.0, 1.0) * 0.9
			sr["life"] = life
			_shock_rings[i] = sr
		i -= 1


## ── 7. 灯光、震屏与重置 ──
func _update_hall_lighting(delta: float) -> void:
	if hall_light == null:
		return
	var target: Color = Color(0.58, 0.72, 0.92) if chamber_in_vacuum else (Color(1.0, 0.72, 0.56) if (boss != null and boss.phase == 2) else _base_light_color)
	hall_light.light_color = hall_light.light_color.lerp(target, minf(1.0, delta * 3.0))


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func reset_fight() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	_hitstop_gen += 1
	_clear_all_pylons()
	for sp in _sparks:
		var sn: Node = sp.get("node") as Node
		if is_instance_valid(sn):
			sn.queue_free()
	_sparks.clear()
	for sr in _shock_rings:
		var srn: Node = sr.get("node") as Node
		if is_instance_valid(srn):
			srn.queue_free()
	_shock_rings.clear()
	for p in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(p):
			p.queue_free()

	cores_destroyed_by_player = 0
	overload_triggers = 0
	last_overload_damage = 0
	last_overload_cores_detonated = 0
	pylons_spawned_total = 0
	_overload_cd = 0.0
	_ult_pressed_window = 0.0
	_escape_hold_timer = 0.0
	chamber_gravity = GRAVITY_P1_LOW
	chamber_in_vacuum = false

	if player != null:
		player.gravity_strength = GRAVITY_P1_LOW
		if player.has_method("set_in_vacuum"):
			player.set_in_vacuum(false)
		else:
			player.in_vacuum = false
		player.reset_for_playground(PLAYER_START_POS)
		player.collision_mask = 1
		_prev_overcharge = player.overcharge_energy
		_prev_normal_energy = player.normal_energy

	if boss != null:
		boss.force_retry_reset()

	_spawn_initial_cores()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重置！踩黑背弹跳不掉血 · 抢 ◆ 芯 · 红激光 [B+LB] 甩头自咬！", Color(0.46, 0.96, 1.0))


func _on_escape_entered(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = true
		_show_toast("停运手动拉闸：长按 [Y] 0.8s 返回总菜单", Color(0.46, 0.96, 1.0))


func _on_escape_exited(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = false
		_escape_hold_timer = 0.0


func _escape_to_hub() -> void:
	Engine.time_scale = 1.0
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
	# 防护：绝不能在 D-60 或 B+LB 真时停期间把 time_scale 冲回 1.0！
	if _hitstop_active or _is_any_true_freeze_active():
		return
	_hitstop_active = true
	_hitstop_gen += 1
	var my_gen: int = _hitstop_gen
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	if my_gen != _hitstop_gen:
		return
	_hitstop_active = false
	if not _is_any_true_freeze_active():
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(0.92, 0.96, 1.0, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.72, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase == 2 and player != null:
		chamber_gravity = GRAVITY_P2_ZERO
		player.gravity_strength = GRAVITY_P2_ZERO
		if chamber_in_vacuum:
			_show_toast("P2 真空 0.0g！水母失效，请用 RB 喷气 · 双琥珀扣齐亮！", Color(1.0, 0.44, 0.20))
		else:
			_show_toast("P2 失重 0.0g！方向键只转朝向 · 点 A 喷游 / 按住 A 刹车！", Color(1.0, 0.44, 0.20))
	_refresh_boss_hud()


func _on_segment_count_changed(_count: int) -> void:
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	_clear_all_pylons()
	_refresh_boss_hud()
	_spawn_spark_burst(boss.global_position, 18, Color(0.32, 0.98, 0.62))
	_show_toast("✓ 胜利！超导检修缆蜈已盘卷休眠（按 R 再战）", Color(0.46, 0.98, 0.68))


## ── 8. HUD 刷新 ──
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
		state_label.text = "状态：" + player.get_state_label_text()


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	if boss_hp_bar != null:
		boss_hp_bar.max_value = boss.max_hp
		boss_hp_bar.value = boss.hp
	if boss_hp_text != null:
		boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss_phase_label != null:
		var env_tag: String = "真空" if chamber_in_vacuum else "增压"
		var g_ratio: float = chamber_gravity / 34.0
		var zero_g_hint: String = (" · RB喷气" if chamber_in_vacuum else " · 点A喷游") if chamber_gravity <= 0.01 else ""
		if boss.is_defeated:
			boss_phase_label.text = "✓ 盘缆休眠"
			boss_phase_label.add_theme_color_override("font_color", Color(0.46, 0.98, 0.68))
		elif boss.phase == 2:
			boss_phase_label.text = "P2 · %.1fg %s%s · 过热单虫" % [g_ratio, env_tag, zero_g_hint]
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.40, 0.20))
		else:
			boss_phase_label.text = "P1 · %.1fg %s%s" % [g_ratio, env_tag, zero_g_hint]
			boss_phase_label.add_theme_color_override("font_color", Color(0.45, 0.96, 1.0))
	if segment_label != null:
		segment_label.text = "体节：%d / %d" % [boss.seg_count, BossCableworm.MAX_SEGMENTS]
	if core_label != null:
		core_label.text = "◆ 电容芯：%d" % get_live_core_count()
	if pylon_label != null:
		pylon_label.text = "电桩：%d / %d" % [_pylons.size(), MAX_HAZARD_PYLONS]
	if boss_state_label != null:
		boss_state_label.text = boss.get_state_display_text()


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
