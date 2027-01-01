extends Node3D

## 09 · C-04「圈地大茧 Boss（渊核母茧）」舞台总控
## 场地：34.0m × 22.0m 永久 0.0g 增压磁束封环舱（X ∈ [-17, 17], Y ∈ [0, 22]）
## - 玩家常态 gravity_strength = 0.0, in_vacuum = false（A 360° 水母 / 长按 A 张伞刹车 / 松手滑行）
## - 4 个黄铜抓钩环（RT）+ 多层冰蓝瓷质跳台 + 右上角高位 D-77 沉压阀逃跑门（B 0.6s）
## - 核心签名机制：Y 键 0.28s 空气刹停落钉（可被 RB/LB 零延迟取消！P2 局部真空气泡内无空气刹停）
##   - 上限 6 颗钉 / 总缆长 ≤ 32.0m（超限无报错自动顶掉最早 1 颗）
##   - 零争议自动闭环：新线段与非相邻旧线段相交，或末钉靠近首钉（<= 2.6m），
##     且圈内含 >= 1 颗暗炭渣团 OR 母茧（严禁空环误爆！）→ 自动封口金环内爆！
##   - 内爆伤害：1~2 渣 6 HP / 3~5 渣 12 HP / 单包母茧 16 HP / 母茧+渣 20 HP（过载缆 +4 HP！）
##   - 内爆爆出 3~4 颗回蓝珠 + 轻柔外扩气流圈，绝不晕倒母茧，整场丝滑 0.0g 舞步！
## - LT 收束磁网（>= 2 钉，+1.5m 扩吸半径强爆！）

const ARENA_MIN_X: float = -17.0
const ARENA_MAX_X: float = 17.0
const ARENA_MIN_Y: float = 0.0
const ARENA_MAX_Y: float = 22.0
const PIN_CLAMP_MARGIN: float = 0.85

const MAX_PINS: int = 6
const MAX_CABLE_LENGTH: float = 32.0
const PIN_MIN_SPACING: float = 0.72
const PIN_SETTLE_DURATION: float = 0.28
const CLOSE_SNAP_RADIUS: float = 2.60
const CABLE_IDLE_TIMEOUT: float = 14.0
const CABLE_EXTEND_BONUS: float = 4.0
const LT_EXTRA_CAPTURE_RADIUS: float = 1.50
const BOSS_CAPTURE_MARGIN: float = 1.75
const SLAG_CAPTURE_RADIUS: float = 0.62

const MAX_SLAG_ORBS: int = 8
const INITIAL_SLAG_COUNT: int = 5
const MAX_MOTHS: int = 2
const MOTH_YANK_DURATION: float = 1.25
const MOTH_SPEED: float = 4.2

const LOOP_DMG_SMALL_SLAG: int = 6
const LOOP_DMG_MANY_SLAG: int = 12
const LOOP_DMG_BOSS_ONLY: int = 16
const LOOP_DMG_BOSS_AND_SLAG: int = 20
const LOOP_OVERCHARGE_BONUS: int = 4

const PLAYER_START_POS := Vector3(-8.5, 9.8, 0.0)
const BOSS_START_POS := Vector3(5.4, 11.2, 0.0)
const ESCAPE_HOLD_DURATION: float = 0.60

const VACUUM_BUBBLE_SPECS: Array[Dictionary] = [
	{"center": Vector2(-8.2, 12.6), "radius": 3.85, "orbit_x": 0.9, "orbit_y": 0.55, "speed": 0.42},
	{"center": Vector2(8.4, 8.8), "radius": 3.70, "orbit_x": 0.8, "orbit_y": 0.60, "speed": 0.36},
]


## 暗炭渣电团（挂入 &"enemies" 以便 X/J 鞭击推聚，stun_timer 设为常正防止触碰误伤玩家）
class SlagOrbEntity extends Node3D:
	var vel: Vector2 = Vector2.ZERO
	var radius: float = 0.55
	var hp: int = 999
	var max_hp: int = 1
	var is_defeated: bool = false
	var is_grabbed: bool = false
	var is_flung: bool = false
	var stun_timer: float = 999.0
	var is_parryable: bool = false
	var attack_weight: StringName = &"light"
	var highlighted: bool = false
	var herd_flash_timer: float = 0.0
	var _mesh: MeshInstance3D
	var _mat: StandardMaterial3D
	var _lock_ring: MeshInstance3D

	func _ready() -> void:
		add_to_group(&"slag_orbs")
		add_to_group(&"enemies")
		_build_visual()

	func _build_visual() -> void:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.16, 0.19, 0.24)
		_mat.roughness = 0.45
		_mat.metallic = 0.38
		_mat.emission_enabled = true
		_mat.emission = Color(0.42, 0.84, 1.0)
		_mat.emission_energy_multiplier = 0.48
		_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = radius
		sm.height = radius * 2.0
		sm.radial_segments = 18
		sm.rings = 10
		_mesh.mesh = sm
		_mesh.set_surface_override_material(0, _mat)
		add_child(_mesh)

		var ring_mat := StandardMaterial3D.new()
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.albedo_color = Color(1.0, 0.88, 0.26, 0.94)
		_lock_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = radius + 0.18
		tm.outer_radius = radius + 0.30
		tm.rings = 24
		tm.ring_segments = 8
		_lock_ring.mesh = tm
		_lock_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		_lock_ring.set_surface_override_material(0, ring_mat)
		_lock_ring.visible = false
		add_child(_lock_ring)

	func get_hit_center() -> Vector3:
		return global_position

	func get_hit_half_extents() -> Vector2:
		return Vector2(radius, radius)

	func get_attack_weight() -> StringName:
		return &"light"

	func allows_safe_bounce() -> bool:
		return true

	func take_damage(_amount: int, hit_dir: Vector3 = Vector3.RIGHT, _cause_stun: bool = false, _ignore_cd: bool = false, _src: StringName = &"") -> bool:
		var d := Vector2(hit_dir.x, hit_dir.y)
		if d.length_squared() < 0.01:
			d = Vector2.RIGHT
		vel += d.normalized() * 11.5
		if vel.length() > 14.0:
			vel = vel.normalized() * 14.0
		herd_flash_timer = 0.25
		return true

	func update_visual(delta: float, is_locked: bool) -> void:
		highlighted = is_locked
		herd_flash_timer = maxf(0.0, herd_flash_timer - delta)
		if _lock_ring != null:
			_lock_ring.visible = is_locked
		if _mat != null:
			if herd_flash_timer > 0.0:
				_mat.emission = Color(1.0, 0.86, 0.30)
				_mat.emission_energy_multiplier = 2.2
			elif is_locked:
				_mat.emission = Color(1.0, 0.82, 0.26)
				_mat.emission_energy_multiplier = 1.65
			else:
				_mat.emission = Color(0.42, 0.84, 1.0)
				_mat.emission_energy_multiplier = 0.55


## 扯钉小电蛾（飞向玩家铜钉尝试拔起，X/J 一鞭秒斩）
class ElectricMothEntity extends Node3D:
	var hp: int = 1
	var max_hp: int = 1
	var is_defeated: bool = false
	var is_grabbed: bool = false
	var is_flung: bool = false
	var stun_timer: float = 0.0
	var is_parryable: bool = false
	var attack_weight: StringName = &"light"
	var yank_timer: float = 0.0
	var target_pin_idx: int = -1
	var _anim: float = 0.0
	var _wing_l: MeshInstance3D
	var _wing_r: MeshInstance3D

	func _ready() -> void:
		add_to_group(&"electric_moths")
		add_to_group(&"enemies")
		_build_visual()

	func _build_visual() -> void:
		var body_mat := StandardMaterial3D.new()
		body_mat.albedo_color = Color(0.28, 0.88, 1.0)
		body_mat.emission_enabled = true
		body_mat.emission = Color(0.28, 0.90, 1.0)
		body_mat.emission_energy_multiplier = 2.4

		var body := MeshInstance3D.new()
		var bm := SphereMesh.new()
		bm.radius = 0.26
		bm.height = 0.52
		body.mesh = bm
		body.set_surface_override_material(0, body_mat)
		add_child(body)

		var wing_mat := StandardMaterial3D.new()
		wing_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wing_mat.albedo_color = Color(0.76, 0.62, 1.0, 0.86)
		wing_mat.emission_enabled = true
		wing_mat.emission = Color(0.68, 0.44, 1.0)
		wing_mat.emission_energy_multiplier = 1.8
		var wm := BoxMesh.new()
		wm.size = Vector3(0.56, 0.28, 0.06)

		_wing_l = MeshInstance3D.new()
		_wing_l.mesh = wm
		_wing_l.position = Vector3(-0.34, 0.14, 0.0)
		_wing_l.set_surface_override_material(0, wing_mat)
		add_child(_wing_l)

		_wing_r = MeshInstance3D.new()
		_wing_r.mesh = wm
		_wing_r.position = Vector3(0.34, 0.14, 0.0)
		_wing_r.set_surface_override_material(0, wing_mat)
		add_child(_wing_r)

	func get_hit_center() -> Vector3:
		return global_position

	func get_hit_half_extents() -> Vector2:
		return Vector2(0.58, 0.46)

	func get_attack_weight() -> StringName:
		return &"light"

	func allows_safe_bounce() -> bool:
		return true

	func take_damage(amount: int, _hit_dir: Vector3 = Vector3.ZERO, _cause_stun: bool = false, _ignore_cd: bool = false, _src: StringName = &"") -> bool:
		if is_defeated:
			return false
		hp = maxi(0, hp - maxi(1, amount))
		if hp <= 0:
			is_defeated = true
			queue_free()
		return true

	func flutter(delta: float) -> void:
		_anim += delta
		var flap: float = sin(_anim * 26.0) * 0.65
		if _wing_l != null:
			_wing_l.rotation.z = flap
		if _wing_r != null:
			_wing_r.rotation.z = -flap


@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossCocoon = $BossCocoon
@onready var decor_root: Node3D = $BayDecor
@onready var dynamic_root: Node3D = $DynamicObjects
@onready var escape_zone: Area3D = $EscapeZone
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeText
@onready var pin_status_label: Label = $HUD/TopLeft/Panel/VBox/PinStatusLabel
@onready var env_label: Label = $HUD/TopLeft/Panel/VBox/EnvLabel
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var meta_slag_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/SlagLabel
@onready var meta_loop_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/LoopLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton

# 铜钉与金磁缆状态（对外可读，供冒烟测试与 HUD 查验）
var pins: Array[Vector2] = []
var pin_settle_pending: bool = false
var pin_settle_timer: float = 0.0
var cable_idle_timer: float = 0.0
var cable_warn_timer: float = 0.0
var cable_zap_count: int = 0
var loop_overcharged: bool = false
var overcharge_bonus_hp: int = 0
var player_in_vacuum_bubble: bool = false

# 统计指标（方便 HUD 与冒烟测试验证）
var loops_closed_count: int = 0
var empty_loops_rejected_count: int = 0
var pins_recycled_count: int = 0
var settle_cancelled_count: int = 0
var last_loop_damage: int = 0
var last_loop_slag_count: int = 0
var last_loop_had_boss: bool = false
var last_loop_overcharged: bool = false
var last_refill_orbs_spawned: int = 0
var moths_killed_count: int = 0
var pins_yanked_count: int = 0
var lt_tighten_count: int = 0
var vacuum_bubbles_active: bool = false

var _pin_nodes: Array[Node3D] = []
var _cable_beams: Array[MeshInstance3D] = []
var _preview_beam: MeshInstance3D = null
var _cable_mat: StandardMaterial3D
var _preview_mat: StandardMaterial3D
var _pin_mat: StandardMaterial3D
var _boss_preview_ring: MeshInstance3D = null

var _slag_orbs: Array[SlagOrbEntity] = []
var _moths: Array[ElectricMothEntity] = []
var _refill_orbs: Array[Dictionary] = []
var _vacuum_bubbles: Array[Dictionary] = []
var _fx_rings: Array[Dictionary] = []
var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont

var _prev_retry_down: bool = false
var _prev_ultimate_down: bool = false
var _player_in_escape_zone: bool = false
var _escape_hold_timer: float = 0.0
var _toast_timer: float = 0.0
var _suppress_no_oc_toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _hitstop_active: bool = false
var _anim_time: float = 0.0
var _cable_zap_cd: float = 0.0


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_build_porcelain_chamber_decor()
	_init_cable_materials()
	_build_vacuum_bubbles()
	_build_hp_pips()
	_apply_cjk_system_font()

	if player != null:
		player.collision_mask = 1
		player.gravity_strength = 0.0
		player.set_in_vacuum(false)
		player.flipper_override_active = true
		player.audio_chime = audio_chime
		player.overcharge_energy = 100.0
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_on_player_feedback)
		player.flipper_pulse_triggered.connect(_on_player_pin_input)
		player.chime_started.connect(_on_player_pin_input)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if boss != null:
		boss.audio_chime = audio_chime
		boss.set_player_ref(player)
		boss.set_count_callbacks(_get_slag_count, _get_moth_count)
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.spawn_slag_requested.connect(_spawn_slag_burst)
		boss.fire_needle_requested.connect(_spawn_static_needle)
		boss.spawn_moth_requested.connect(_spawn_electric_moth)
		boss.electric_ring_requested.connect(_on_boss_electric_ring)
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
		camera.position = Vector3(0.0, 11.0, 32.5)
		camera.rotation = Vector3.ZERO
		camera.fov = 42.0

	_spawn_slag_burst(INITIAL_SLAG_COUNT, BOSS_START_POS)
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("0.0g 增压封环舱：A 水母飞 · Y 刹停布钉 · 绕包渣团或母茧自动金环内爆！", Color(1.0, 0.88, 0.34))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_toast_timer = maxf(0.0, _toast_timer - delta)
	_suppress_no_oc_toast_timer = maxf(0.0, _suppress_no_oc_toast_timer - delta)
	_cable_zap_cd = maxf(0.0, _cable_zap_cd - delta)
	if _toast_timer <= 0.0 and toast_label != null and toast_label.text != "":
		toast_label.text = ""

	# R 秒重打边沿
	var r_down: bool = Input.is_physical_key_pressed(KEY_R)
	if r_down and not _prev_retry_down:
		reset_fight()
		_prev_retry_down = r_down
		return
	_prev_retry_down = r_down

	# LT 收束磁网拦截（在 EevoPlayer 处理之前抢跑扣除 1 爆槽，避免误放洪钟震波）
	var u_down: bool = Input.is_action_pressed(&"ultimate")
	var u_just: bool = u_down and not _prev_ultimate_down
	_prev_ultimate_down = u_down
	if u_just and pins.size() >= 2 and player != null:
		if player.overcharge_energy >= 100.0:
			_suppress_no_oc_toast_timer = 0.20
			trigger_lt_tighten_net(true)
		else:
			_show_toast("收束磁网需 1 格爆槽（LB 吞针 / B+LB 震停可攒！）", Color(0.95, 0.54, 0.36))

	# D-77 右上高位沉压阀逃跑门：纯 B 持续按住 0.6s 撤离
	if _player_in_escape_zone and Input.is_action_pressed(&"iron_ball"):
		_escape_hold_timer += delta
		if _escape_hold_timer >= ESCAPE_HOLD_DURATION:
			_escape_to_hub()
			return
	else:
		_escape_hold_timer = 0.0

	# D-60 真时停时冻结舞台，确保 360° 瞄准稳定
	if player != null and player.has_swallowed_projectile:
		_update_camera_shake(delta)
		return

	_tick_vacuum_bubbles(delta)
	_tick_pin_settle(delta)
	_tick_cable_timers(delta)
	_tick_slag_orbs(delta)
	_tick_moths(delta)
	_tick_projectiles(delta)
	_tick_refill_orbs(delta)
	_tick_fx_rings(delta)
	_update_preview_highlights()
	_update_cable_visuals()
	_update_camera_shake(delta)
	_refresh_boss_hud()
	_refresh_player_hud()


## ── 1. 场景装饰与材质 ──
func _build_porcelain_chamber_decor() -> void:
	if decor_root == null:
		return
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.24, 0.44, 0.58)
	ring_mat.metallic = 0.62
	ring_mat.roughness = 0.34
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.18, 0.56, 0.78)
	ring_mat.emission_energy_multiplier = 0.45

	# 背景巨大磁束封环装饰
	for spec in [
		{"r_in": 9.4, "r_out": 9.85, "z": -3.8},
		{"r_in": 13.6, "r_out": 14.0, "z": -4.2},
	]:
		var m := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = float(spec["r_in"])
		t.outer_radius = float(spec["r_out"])
		t.rings = 56
		t.ring_segments = 12
		m.mesh = t
		m.position = Vector3(0.0, 11.0, float(spec["z"]))
		m.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		m.set_surface_override_material(0, ring_mat)
		decor_root.add_child(m)

	# 冰蓝瓷拱廊立柱剪影
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.18, 0.28, 0.36)
	pillar_mat.roughness = 0.42
	pillar_mat.metallic = 0.32
	var pm := BoxMesh.new()
	pm.size = Vector3(0.72, 22.0, 0.8)
	for px in [-14.0, -7.0, 7.0, 14.0]:
		var p := MeshInstance3D.new()
		p.mesh = pm
		p.position = Vector3(px, 11.0, -4.5)
		p.set_surface_override_material(0, pillar_mat)
		decor_root.add_child(p)


func _init_cable_materials() -> void:
	_pin_mat = StandardMaterial3D.new()
	_pin_mat.albedo_color = Color(0.95, 0.74, 0.26)
	_pin_mat.metallic = 0.85
	_pin_mat.roughness = 0.22
	_pin_mat.emission_enabled = true
	_pin_mat.emission = Color(1.0, 0.80, 0.26)
	_pin_mat.emission_energy_multiplier = 1.6

	_cable_mat = StandardMaterial3D.new()
	_cable_mat.albedo_color = Color(1.0, 0.84, 0.30)
	_cable_mat.emission_enabled = true
	_cable_mat.emission = Color(1.0, 0.78, 0.24)
	_cable_mat.emission_energy_multiplier = 2.4

	_preview_mat = StandardMaterial3D.new()
	_preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_preview_mat.albedo_color = Color(1.0, 0.88, 0.38, 0.42)

	_preview_beam = _create_beam_mesh(_preview_mat, 0.08)
	_preview_beam.visible = false
	dynamic_root.add_child(_preview_beam)

	var bp_mat := StandardMaterial3D.new()
	bp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bp_mat.albedo_color = Color(1.0, 0.88, 0.24, 0.90)
	_boss_preview_ring = MeshInstance3D.new()
	var br := TorusMesh.new()
	br.inner_radius = 2.02
	br.outer_radius = 2.24
	br.rings = 40
	br.ring_segments = 10
	_boss_preview_ring.mesh = br
	_boss_preview_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_boss_preview_ring.set_surface_override_material(0, bp_mat)
	_boss_preview_ring.visible = false
	dynamic_root.add_child(_boss_preview_ring)


func _create_beam_mesh(mat: StandardMaterial3D, thickness: float = 0.14) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.0, thickness, 0.10)
	m.mesh = box
	m.set_surface_override_material(0, mat)
	return m


## ── 2. P2 局部可逆真空气泡（不切断铜缆！）──
func _build_vacuum_bubbles() -> void:
	_vacuum_bubbles.clear()
	for i in range(VACUUM_BUBBLE_SPECS.size()):
		var sp: Dictionary = VACUUM_BUBBLE_SPECS[i]
		var r: float = float(sp["radius"])
		var holder := Node3D.new()
		holder.name = "VacuumBubble_%d" % i
		holder.add_to_group(&"vacuum_bubbles")
		holder.visible = false
		dynamic_root.add_child(holder)

		var sphere_mat := StandardMaterial3D.new()
		sphere_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sphere_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sphere_mat.albedo_color = Color(0.28, 0.16, 0.52, 0.22)
		var sphere := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 28
		sm.rings = 16
		sphere.mesh = sm
		sphere.set_surface_override_material(0, sphere_mat)
		holder.add_child(sphere)

		var rim_mat := StandardMaterial3D.new()
		rim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rim_mat.albedo_color = Color(0.76, 0.58, 1.0, 0.85)
		var rim := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = r - 0.10
		tm.outer_radius = r + 0.08
		tm.rings = 48
		tm.ring_segments = 10
		rim.mesh = tm
		rim.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		rim.set_surface_override_material(0, rim_mat)
		holder.add_child(rim)

		var lbl := Label3D.new()
		lbl.text = "真空气泡"
		lbl.position = Vector3(0.0, r + 0.45, 0.3)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.font_size = 24
		lbl.pixel_size = 0.01
		lbl.modulate = Color(0.84, 0.72, 1.0, 0.92)
		lbl.outline_size = 5
		lbl.outline_modulate = Color(0.06, 0.04, 0.12, 0.9)
		if _sys_font != null:
			lbl.font = _sys_font
		holder.add_child(lbl)

		var base_c: Vector2 = sp["center"]
		holder.position = Vector3(base_c.x, base_c.y, 0.0)
		_vacuum_bubbles.append({
			"node": holder,
			"base_center": base_c,
			"center": base_c,
			"radius": r,
			"orbit_x": float(sp["orbit_x"]),
			"orbit_y": float(sp["orbit_y"]),
			"speed": float(sp["speed"]),
		})


func spawn_p2_vacuum_bubbles() -> void:
	vacuum_bubbles_active = true
	for b in _vacuum_bubbles:
		var node := b["node"] as Node3D
		if node != null:
			node.visible = true


func hide_vacuum_bubbles() -> void:
	vacuum_bubbles_active = false
	player_in_vacuum_bubble = false
	for b in _vacuum_bubbles:
		var node := b["node"] as Node3D
		if node != null:
			node.visible = false
	if player != null:
		player.set_in_vacuum(false)


func is_pos_in_vacuum_bubble(pos: Vector2) -> bool:
	if not vacuum_bubbles_active:
		return false
	for b in _vacuum_bubbles:
		var c: Vector2 = b["center"]
		if pos.distance_to(c) <= float(b["radius"]):
			return true
	return false


func _tick_vacuum_bubbles(_delta: float) -> void:
	if not vacuum_bubbles_active:
		if player_in_vacuum_bubble:
			player_in_vacuum_bubble = false
			if player != null:
				player.set_in_vacuum(false)
		return
	var inside_any: bool = false
	var p2 := Vector2(player.global_position.x, player.global_position.y) if player != null else Vector2.ZERO
	for i in range(_vacuum_bubbles.size()):
		var b: Dictionary = _vacuum_bubbles[i]
		var bc: Vector2 = b["base_center"]
		var spd: float = float(b["speed"])
		var cur_c := Vector2(
			bc.x + cos(_anim_time * spd + float(i) * 1.7) * float(b["orbit_x"]),
			bc.y + sin(_anim_time * spd * 1.3 + float(i) * 2.1) * float(b["orbit_y"])
		)
		b["center"] = cur_c
		_vacuum_bubbles[i] = b
		var node := b["node"] as Node3D
		if node != null:
			node.position = Vector3(cur_c.x, cur_c.y, 0.0)
		if p2.distance_to(cur_c) <= float(b["radius"]):
			inside_any = true
	if inside_any != player_in_vacuum_bubble:
		player_in_vacuum_bubble = inside_any
		if player != null:
			player.set_in_vacuum(inside_any)
		if inside_any:
			_show_toast("进入真空气泡！无空气刹停，用 RB 喷气（铜缆不会断！）", Color(0.82, 0.68, 1.0))
		else:
			_show_toast("离开真空气泡，恢复增压水母操控！", Color(0.48, 0.96, 1.0))


## ── 3. Y 键便携黄铜锚钉 + 0.28s 空气刹停（可被 RB/LB 秒取消！）──
func _on_player_pin_input() -> void:
	if player == null or player.current_state == EevoPlayer.MoveState.RESPAWN:
		return
	if boss != null and boss.is_defeated:
		return
	# P2 真空气泡内物理诚实：无空气阻尼，绝不做空气刹停，直接原地落钉！
	if player.in_vacuum:
		place_pin_at(Vector2(player.global_position.x, player.global_position.y))
		return
	if pin_settle_pending:
		return
	pin_settle_pending = true
	pin_settle_timer = PIN_SETTLE_DURATION


func _tick_pin_settle(delta: float) -> void:
	if not pin_settle_pending:
		return
	# 刹停期间若按下 RB 喷气或 LB 弹反 → 零延迟秒取消（不落钉），防紧急躲针掉血！
	if Input.is_action_pressed(&"dash_jet") or Input.is_action_pressed(&"bell_tuck"):
		pin_settle_pending = false
		pin_settle_timer = 0.0
		settle_cancelled_count += 1
		_show_toast("已取消布钉刹停（零延迟闪避！）", Color(0.76, 0.88, 0.96))
		return
	if player != null and not player.in_vacuum:
		player.velocity = player.velocity.move_toward(Vector3.ZERO, 42.0 * delta)
	pin_settle_timer -= delta
	if pin_settle_timer <= 0.0:
		pin_settle_pending = false
		pin_settle_timer = 0.0
		if player != null:
			place_pin_at(Vector2(player.global_position.x, player.global_position.y))


## 在指定 XY 位置落下黄铜锚钉，自动维护 6 钉 / 32m 上限并检测闭环内爆
func place_pin_at(raw_pos: Vector2, force: bool = false) -> bool:
	var pos := Vector2(
		clampf(raw_pos.x, ARENA_MIN_X + PIN_CLAMP_MARGIN, ARENA_MAX_X - PIN_CLAMP_MARGIN),
		clampf(raw_pos.y, ARENA_MIN_Y + PIN_CLAMP_MARGIN, ARENA_MAX_Y - PIN_CLAMP_MARGIN)
	)
	if not force and not pins.is_empty() and pins[pins.size() - 1].distance_to(pos) < PIN_MIN_SPACING:
		return false

	pins.append(pos)
	cable_idle_timer = minf(CABLE_IDLE_TIMEOUT, maxf(cable_idle_timer + CABLE_EXTEND_BONUS, CABLE_IDLE_TIMEOUT))
	if audio_chime != null:
		audio_chime.play_flipper_snap()
	_spawn_fx_ring(Vector3(pos.x, pos.y, 0.15), Color(1.0, 0.84, 0.30), 1.3, 0.24)

	# 先在未裁老钉前尝试闭环判定（让第 6 钉精确回咬第 0 钉时不被提前删掉！）
	if _try_auto_close_loop():
		return true

	# 超出 6 钉或总缆长 > 32m 时温和顶掉最早的 1 颗钉（滑行绳，不报错！）
	_enforce_pin_and_length_caps()
	_rebuild_pin_and_beam_nodes()
	return true


func _enforce_pin_and_length_caps() -> void:
	while pins.size() > MAX_PINS:
		pins.remove_at(0)
		pins_recycled_count += 1
	while pins.size() >= 2 and get_total_cable_length() > MAX_CABLE_LENGTH:
		if pins.size() == 2:
			break
		pins.remove_at(0)
		pins_recycled_count += 1


func get_total_cable_length() -> float:
	var total: float = 0.0
	for i in range(pins.size() - 1):
		total += pins[i].distance_to(pins[i + 1])
	return total


func _spawn_pin_visual(pos: Vector2) -> void:
	var node := Node3D.new()
	node.position = Vector3(pos.x, pos.y, 0.12)
	var post := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.14
	cm.bottom_radius = 0.20
	cm.height = 0.65
	post.mesh = cm
	post.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	post.set_surface_override_material(0, _pin_mat)
	node.add_child(post)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.26
	tm.outer_radius = 0.36
	tm.rings = 20
	tm.ring_segments = 8
	ring.mesh = tm
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	ring.set_surface_override_material(0, _cable_mat)
	node.add_child(ring)

	dynamic_root.add_child(node)
	_pin_nodes.append(node)


func _rebuild_pin_and_beam_nodes() -> void:
	for n in _pin_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_pin_nodes.clear()
	for pos in pins:
		_spawn_pin_visual(pos)
	for b in _cable_beams:
		if is_instance_valid(b):
			b.queue_free()
	_cable_beams.clear()
	for _i in range(maxi(0, pins.size() - 1)):
		var beam := _create_beam_mesh(_cable_mat, 0.14)
		dynamic_root.add_child(beam)
		_cable_beams.append(beam)


func _update_cable_visuals() -> void:
	# 保证光束数量始终与线段数一致
	var need: int = maxi(0, pins.size() - 1)
	while _cable_beams.size() < need:
		var beam := _create_beam_mesh(_cable_mat, 0.14)
		dynamic_root.add_child(beam)
		_cable_beams.append(beam)
	while _cable_beams.size() > need:
		var old: MeshInstance3D = _cable_beams.pop_back()
		if is_instance_valid(old):
			old.queue_free()

	# 材质颜色反馈：红警 > 过载亮金青 > 常态暖金
	if cable_warn_timer > 0.0:
		var blink: float = 0.65 + 0.35 * sin(_anim_time * 36.0)
		_cable_mat.albedo_color = Color(1.0, 0.18, 0.14)
		_cable_mat.emission = Color(1.0, 0.16, 0.12)
		_cable_mat.emission_energy_multiplier = 3.8 * blink
	elif loop_overcharged:
		_cable_mat.albedo_color = Color(0.76, 1.0, 0.94)
		_cable_mat.emission = Color(0.42, 1.0, 0.92)
		_cable_mat.emission_energy_multiplier = 3.8
	else:
		_cable_mat.albedo_color = Color(1.0, 0.84, 0.30)
		_cable_mat.emission = Color(1.0, 0.78, 0.24)
		_cable_mat.emission_energy_multiplier = 2.4

	for i in range(need):
		_place_beam(_cable_beams[i], pins[i], pins[i + 1], 0.16 if loop_overcharged else 0.13)

	if _preview_beam != null:
		if pins.size() >= 3:
			_preview_beam.visible = true
			_place_beam(_preview_beam, pins[pins.size() - 1], pins[0], 0.08)
		else:
			_preview_beam.visible = false


func _place_beam(beam: MeshInstance3D, a: Vector2, b: Vector2, thickness: float) -> void:
	var diff: Vector2 = b - a
	var dist: float = maxf(0.05, diff.length())
	var mid: Vector2 = (a + b) * 0.5
	beam.position = Vector3(mid.x, mid.y, 0.12)
	beam.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))
	beam.scale = Vector3(dist, thickness / 0.14, 1.0)


func _tick_cable_timers(delta: float) -> void:
	cable_warn_timer = maxf(0.0, cable_warn_timer - delta)
	if pins.is_empty():
		cable_idle_timer = 0.0
		return
	cable_idle_timer -= delta
	if cable_idle_timer <= 0.0:
		clear_cable()
		_show_toast("铜缆久未续钉已自然消褪", Color(0.76, 0.82, 0.88))


func clear_cable() -> void:
	pins.clear()
	loop_overcharged = false
	overcharge_bonus_hp = 0
	cable_warn_timer = 0.0
	cable_idle_timer = 0.0
	_rebuild_pin_and_beam_nodes()


## ── 4. 零争议自动闭环判定 + 内爆伤害层级 ──
func _try_auto_close_loop() -> bool:
	var n: int = pins.size()
	if n < 3:
		return false

	# 情况 A：新线段与非相邻旧线段相交 → 在交点切尾封成单环（杜绝 8 字死锁！）
	var new_a: Vector2 = pins[n - 2]
	var new_b: Vector2 = pins[n - 1]
	if n >= 4:
		for i in range(n - 3):
			var inter: Dictionary = _segment_intersection(pins[i], pins[i + 1], new_a, new_b)
			if bool(inter["hit"]):
				var poly: Array[Vector2] = [inter["point"] as Vector2]
				for j in range(i + 1, n - 1):
					poly.append(pins[j])
				if _evaluate_and_pop_loop(poly, 0.0, false):
					return true
				empty_loops_rejected_count += 1
				_show_toast("空环未包住渣团或母茧！", Color(0.84, 0.88, 0.94))
				return false

	# 情况 B：末钉靠近首钉（<= 2.6m）→ 自动吸附封口
	if pins[n - 1].distance_to(pins[0]) <= CLOSE_SNAP_RADIUS:
		var poly_b: Array[Vector2] = pins.duplicate()
		if _evaluate_and_pop_loop(poly_b, 0.0, false):
			return true
		empty_loops_rejected_count += 1
		_show_toast("空环未包住渣团或母茧！绕过目标再闭环", Color(0.84, 0.88, 0.94))
		return false
	return false


## LT 收束磁网：>= 2 钉即可强行拉直扩吸 +1.5m 收网内爆！
func trigger_lt_tighten_net(consume_overcharge: bool = true) -> bool:
	if pins.size() < 2:
		return false
	if consume_overcharge:
		if player == null or player.overcharge_energy < 100.0:
			return false
		player.overcharge_energy = maxf(0.0, player.overcharge_energy - 100.0)
		player.stats_changed.emit()

	lt_tighten_count += 1
	var poly: Array[Vector2] = pins.duplicate()
	var popped: bool = _evaluate_and_pop_loop(poly, LT_EXTRA_CAPTURE_RADIUS, true)
	if not popped:
		# 仍收拢清除空网并给出一圈金波提醒
		var c: Vector2 = _polygon_centroid(poly)
		clear_cable()
		_spawn_fx_ring(Vector3(c.x, c.y, 0.2), Color(1.0, 0.88, 0.28), 3.6, 0.34)
		_show_toast("LT 收束磁网（未捉到目标）", Color(0.92, 0.84, 0.56))
	return popped


func _evaluate_and_pop_loop(poly: Array[Vector2], extra_radius: float, allow_two_pin: bool) -> bool:
	var targets: Dictionary = _collect_enclosed_targets(poly, extra_radius, allow_two_pin)
	var hit_boss: bool = bool(targets["has_boss"])
	var slag_indices: Array = targets["slag_indices"]
	var slag_count: int = slag_indices.size()

	# 严禁空环误爆！
	if not hit_boss and slag_count == 0:
		return false

	var base_dmg: int = 0
	if hit_boss and slag_count > 0:
		base_dmg = LOOP_DMG_BOSS_AND_SLAG
	elif hit_boss:
		base_dmg = LOOP_DMG_BOSS_ONLY
	elif slag_count >= 3:
		base_dmg = LOOP_DMG_MANY_SLAG
	else:
		base_dmg = LOOP_DMG_SMALL_SLAG

	var had_overcharge: bool = loop_overcharged
	var total_dmg: int = base_dmg + (LOOP_OVERCHARGE_BONUS if had_overcharge else 0)
	var centroid: Vector2 = _polygon_centroid(poly)

	loops_closed_count += 1
	last_loop_damage = total_dmg
	last_loop_slag_count = slag_count
	last_loop_had_boss = hit_boss
	last_loop_overcharged = had_overcharge

	# 移除被内爆净化的暗炭渣团（降序删索引）
	slag_indices.sort()
	for idx in range(slag_indices.size() - 1, -1, -1):
		var si: int = int(slag_indices[idx])
		if si >= 0 and si < _slag_orbs.size():
			var orb: SlagOrbEntity = _slag_orbs[si]
			if is_instance_valid(orb):
				_spawn_fx_ring(orb.global_position, Color(0.46, 0.96, 1.0), 1.4, 0.25)
				orb.queue_free()
			_slag_orbs.remove_at(si)

	# 结算母茧伤害（不晕倒，维持丝滑舞步！）
	if boss != null and not boss.is_defeated:
		boss.apply_loop_implosion_damage(total_dmg, centroid)

	# 爆出 3~4 颗回蓝能量珠 + 轻柔外扩气流圈
	var orb_n: int = 4 if (hit_boss or had_overcharge or slag_count >= 3) else 3
	_spawn_refill_orbs(centroid, orb_n)
	last_refill_orbs_spawned = orb_n

	if player != null:
		var p_vec := Vector2(player.global_position.x - centroid.x, player.global_position.y - centroid.y)
		if p_vec.length() <= 11.0:
			var push_dir: Vector2 = p_vec.normalized() if p_vec.length_squared() > 0.04 else Vector2(0.0, 1.0)
			player.velocity = Vector3(push_dir.x * 8.2, push_dir.y * 8.2, 0.0)

	clear_cable()

	var flash_col: Color = Color(0.46, 1.0, 0.92) if had_overcharge else Color(1.0, 0.86, 0.28)
	_spawn_fx_ring(Vector3(centroid.x, centroid.y, 0.25), flash_col, 6.2, 0.42)
	_spawn_fx_ring(Vector3(centroid.x, centroid.y, 0.22), Color(0.48, 0.96, 1.0), 9.0, 0.55)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
		audio_chime.play_parry_ding()
	_on_camera_shake(0.42 if hit_boss else 0.26, 0.24)
	_on_hitstop(0.06 if hit_boss else 0.04)
	_pulse_flash_overlay(Color(flash_col.r, flash_col.g, flash_col.b, 0.24), 0.22)

	var tag: String = "过载！" if had_overcharge else ""
	_show_toast("★ 金环内爆 %s-%d HP！（渣团×%d%s）" % [tag, total_dmg, slag_count, (" + 母茧" if hit_boss else "")], flash_col)
	return true


func _collect_enclosed_targets(poly: Array[Vector2], extra_radius: float, allow_two_pin: bool = false) -> Dictionary:
	var slag_indices: Array = []
	var has_boss: bool = false
	if poly.size() == 2 and allow_two_pin:
		var a: Vector2 = poly[0]
		var b: Vector2 = poly[1]
		for i in range(_slag_orbs.size()):
			var orb := _slag_orbs[i]
			if not is_instance_valid(orb):
				continue
			if _dist_point_to_segment(Vector2(orb.global_position.x, orb.global_position.y), a, b) <= SLAG_CAPTURE_RADIUS + extra_radius:
				slag_indices.append(i)
		if boss != null and not boss.is_defeated:
			var bp := Vector2(boss.global_position.x, boss.global_position.y)
			if _dist_point_to_segment(bp, a, b) <= BOSS_CAPTURE_MARGIN + extra_radius:
				has_boss = true
		return {"has_boss": has_boss, "slag_indices": slag_indices}

	if poly.size() < 3:
		return {"has_boss": false, "slag_indices": slag_indices}

	for i in range(_slag_orbs.size()):
		var orb := _slag_orbs[i]
		if not is_instance_valid(orb):
			continue
		var op := Vector2(orb.global_position.x, orb.global_position.y)
		if _point_in_polygon(op, poly) or _dist_point_to_polygon(op, poly) <= SLAG_CAPTURE_RADIUS + extra_radius:
			slag_indices.append(i)

	if boss != null and not boss.is_defeated:
		var bp := Vector2(boss.global_position.x, boss.global_position.y)
		var b_margin: float = BOSS_CAPTURE_MARGIN + extra_radius
		if _point_in_polygon(bp, poly) or (extra_radius > 0.0 and _dist_point_to_polygon(bp, poly) <= b_margin):
			has_boss = true
		elif _dist_point_to_polygon(bp, poly) <= 0.85 and _polygon_area(poly) >= 6.0:
			has_boss = true
	return {"has_boss": has_boss, "slag_indices": slag_indices}


func _update_preview_highlights() -> void:
	var targets: Dictionary = {}
	if pins.size() >= 3:
		targets = _collect_enclosed_targets(pins, 0.0, false)
	var hit_boss: bool = bool(targets.get("has_boss", false))
	var slag_indices: Array = targets.get("slag_indices", [])
	if _boss_preview_ring != null:
		if hit_boss and boss != null and not boss.is_defeated:
			_boss_preview_ring.visible = true
			_boss_preview_ring.position = boss.global_position + Vector3(0.0, 0.0, 0.25)
		else:
			_boss_preview_ring.visible = false
	for i in range(_slag_orbs.size()):
		var orb := _slag_orbs[i]
		if is_instance_valid(orb):
			orb.update_visual(0.016, slag_indices.has(i))


## ── 5. 暗炭渣电团、扯钉小电蛾、静电针与过载交互 ──
func _get_slag_count() -> int:
	return _slag_orbs.size()


func _get_moth_count() -> int:
	return _moths.size()


func _spawn_slag_burst(count: int, origin: Vector3) -> void:
	for i in range(count):
		if _slag_orbs.size() >= MAX_SLAG_ORBS:
			break
		var orb := SlagOrbEntity.new()
		var ang: float = TAU * float(i) / maxf(1.0, float(count)) + randf_range(-0.3, 0.3)
		var dist: float = randf_range(2.6, 5.2)
		var sx: float = clampf(origin.x + cos(ang) * dist, ARENA_MIN_X + 2.2, ARENA_MAX_X - 2.2)
		var sy: float = clampf(origin.y + sin(ang) * dist, ARENA_MIN_Y + 2.5, ARENA_MAX_Y - 2.5)
		orb.position = Vector3(sx, sy, 0.0)
		orb.vel = Vector2(cos(ang), sin(ang)) * randf_range(1.2, 2.4)
		dynamic_root.add_child(orb)
		_slag_orbs.append(orb)


## 供冒烟测试精准摆位渣团
func spawn_slag_at(pos: Vector2) -> SlagOrbEntity:
	var orb := SlagOrbEntity.new()
	orb.position = Vector3(pos.x, pos.y, 0.0)
	orb.vel = Vector2.ZERO
	dynamic_root.add_child(orb)
	_slag_orbs.append(orb)
	return orb


func clear_all_slag_orbs() -> void:
	for orb in _slag_orbs:
		if is_instance_valid(orb):
			orb.queue_free()
	_slag_orbs.clear()


func _tick_slag_orbs(delta: float) -> void:
	for i in range(_slag_orbs.size() - 1, -1, -1):
		var orb := _slag_orbs[i]
		if not is_instance_valid(orb):
			_slag_orbs.remove_at(i)
			continue
		var p := Vector2(orb.global_position.x, orb.global_position.y)
		# 柔和分离避免完全叠死
		for j in range(_slag_orbs.size()):
			if i == j or not is_instance_valid(_slag_orbs[j]):
				continue
			var op := Vector2(_slag_orbs[j].global_position.x, _slag_orbs[j].global_position.y)
			var diff: Vector2 = p - op
			var d: float = diff.length()
			if d > 0.01 and d < 1.25:
				orb.vel += diff.normalized() * (1.25 - d) * 4.5 * delta
		orb.vel = orb.vel.move_toward(Vector2.ZERO, 2.4 * delta)
		p += orb.vel * delta
		if p.x < ARENA_MIN_X + 1.4:
			p.x = ARENA_MIN_X + 1.4
			orb.vel.x = absf(orb.vel.x) * 0.7
		elif p.x > ARENA_MAX_X - 1.4:
			p.x = ARENA_MAX_X - 1.4
			orb.vel.x = -absf(orb.vel.x) * 0.7
		if p.y < ARENA_MIN_Y + 1.4:
			p.y = ARENA_MIN_Y + 1.4
			orb.vel.y = absf(orb.vel.y) * 0.7
		elif p.y > ARENA_MAX_Y - 1.4:
			p.y = ARENA_MAX_Y - 1.4
			orb.vel.y = -absf(orb.vel.y) * 0.7
		orb.global_position = Vector3(p.x, p.y, 0.0)


func _spawn_electric_moth(origin: Vector3) -> void:
	if _moths.size() >= MAX_MOTHS:
		return
	var moth := ElectricMothEntity.new()
	moth.position = origin + Vector3(randf_range(-1.6, 1.6), randf_range(-1.2, 1.2), 0.0)
	dynamic_root.add_child(moth)
	_moths.append(moth)


func _tick_moths(delta: float) -> void:
	for i in range(_moths.size() - 1, -1, -1):
		var moth := _moths[i]
		if not is_instance_valid(moth) or moth.is_defeated:
			moths_killed_count += 1
			_moths.remove_at(i)
			continue
		moth.flutter(delta)
		var target_pos: Vector2
		if not pins.is_empty():
			var best_idx: int = 0
			var best_d: float = 9999.0
			var mp := Vector2(moth.global_position.x, moth.global_position.y)
			for pi in range(pins.size()):
				var d: float = mp.distance_to(pins[pi])
				if d < best_d:
					best_d = d
					best_idx = pi
			target_pos = pins[best_idx]
			if best_d <= 0.78:
				moth.yank_timer += delta
				if moth.yank_timer >= MOTH_YANK_DURATION:
					pins.remove_at(best_idx)
					pins_yanked_count += 1
					moth.yank_timer = 0.0
					_rebuild_pin_and_beam_nodes()
					if audio_chime != null:
						audio_chime.play_wobble_creak()
					_show_toast("电蛾扯掉 1 颗铜钉！快用 X/J 斩蛾护钉！", Color(0.84, 0.62, 1.0))
				continue
			else:
				moth.yank_timer = maxf(0.0, moth.yank_timer - delta)
		elif player != null:
			target_pos = Vector2(player.global_position.x, player.global_position.y) + Vector2(sin(_anim_time * 2.0 + float(i)) * 3.0, 2.4)
		else:
			target_pos = Vector2(0.0, 11.0)

		var cur := Vector2(moth.global_position.x, moth.global_position.y)
		var dir: Vector2 = target_pos - cur
		if dir.length() > 0.1:
			cur += dir.normalized() * MOTH_SPEED * delta
		moth.global_position = Vector3(cur.x, cur.y, 0.0)


func _spawn_static_needle(origin: Vector3, target_pos: Vector3) -> EnemyProjectile:
	var proj := EnemyProjectile.new()
	proj.name = "StaticNeedle"
	proj.can_swallow = true
	proj.owner_enemy = boss

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.30
	col.shape = sph
	proj.add_child(col)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	orb.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.96, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.28, 0.90, 1.0)
	mat.emission_energy_multiplier = 3.2
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	var dir: Vector3 = target_pos - origin
	dir.z = 0.0
	if dir.length_squared() < 0.04:
		dir = Vector3.LEFT
	proj.velocity = dir.normalized() * 7.8
	dynamic_root.add_child(proj)
	proj.global_position = Vector3(origin.x, origin.y, 0.0) + dir.normalized() * 1.9
	return proj


## 检测敌方静电针触缆预警红闪电人 vs 玩家 LB 反吐针触缆过载 +4 HP / 远落成钉
func _tick_projectiles(_delta: float) -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if not (node is EnemyProjectile) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var proj := node as EnemyProjectile
		var p_pos := Vector2(proj.global_position.x, proj.global_position.y)

		if proj.is_player_reflected:
			# 1. 反吐针触碰未闭环铜缆 → 过载 +4 HP 奖励！
			if pins.size() >= 2 and not proj.has_meta(&"cable_charged"):
				if _is_point_near_cable(p_pos, 0.85):
					proj.set_meta(&"cable_charged", true)
					overcharge_loop_cable()
			# 2. 若反吐针飞出远距离或快消逝且未击中母茧 → 远处自动种下起始锚钉！
			if not proj.has_meta(&"spawn_origin"):
				proj.set_meta(&"spawn_origin", p_pos)
			var start_p: Vector2 = proj.get_meta(&"spawn_origin") as Vector2
			var travel: float = p_pos.distance_to(start_p)
			var near_wall: bool = p_pos.x <= ARENA_MIN_X + 1.1 or p_pos.x >= ARENA_MAX_X - 1.1 or p_pos.y <= ARENA_MIN_Y + 1.1 or p_pos.y >= ARENA_MAX_Y - 1.1
			if not proj.has_meta(&"pin_planted") and (near_wall or travel >= 11.0):
				proj.set_meta(&"pin_planted", true)
				place_pin_at(p_pos, true)
				_show_toast("⚡ 远射吞针落地，钉下起始锚钉！", Color(1.0, 0.90, 0.34))
		else:
			# 敌方未弹反静电针碰触铜缆 → 亮红警闪烁 & 若玩家贴缆则电击 1 HP（单根针仅触发一次）
			if pins.size() >= 2 and not proj.has_meta(&"cable_warned") and _is_point_near_cable(p_pos, 0.65):
				proj.set_meta(&"cable_warned", true)
				handle_enemy_needle_hit_cable(p_pos)


func handle_enemy_needle_hit_cable(_hit_pos: Vector2) -> void:
	cable_warn_timer = 0.85
	if audio_chime != null:
		audio_chime.play_guard_break_clack()
	if player != null and _cable_zap_cd <= 0.0:
		var pp := Vector2(player.global_position.x, player.global_position.y)
		if _is_point_near_cable(pp, 1.85):
			_cable_zap_cd = 0.90
			cable_zap_count += 1
			player.take_damage(1, Vector3(-player.facing, 0.3, 0.0), &"cable_zap")
			_show_toast("静电针触缆预警！靠缆被电 -1 HP（LB 反吐可改过载 +4 HP！）", Color(1.0, 0.32, 0.24))
		else:
			_show_toast("静电针击中铜缆！红闪预警（远离缆线或 LB 反吐过载！）", Color(1.0, 0.44, 0.28))


func overcharge_loop_cable() -> void:
	loop_overcharged = true
	overcharge_bonus_hp = LOOP_OVERCHARGE_BONUS
	cable_warn_timer = 0.0
	if audio_chime != null:
		audio_chime.play_parry_ding()
		audio_chime.play_jackpot_chime()
	if not pins.is_empty():
		var c: Vector2 = _polygon_centroid(pins)
		_spawn_fx_ring(Vector3(c.x, c.y, 0.2), Color(0.42, 1.0, 0.92), 4.2, 0.36)
	_show_toast("⚡ 反吐针过载铜缆！本次闭环额外 +4 HP 伤害！", Color(0.46, 1.0, 0.92))


func _is_point_near_cable(pt: Vector2, thresh: float) -> bool:
	for i in range(pins.size() - 1):
		if _dist_point_to_segment(pt, pins[i], pins[i + 1]) <= thresh:
			return true
	return false


func _on_boss_electric_ring(origin: Vector3, radius: float) -> void:
	# 严格遵守：P2 扩散电环绝不切断玩家铜缆，仅在玩家未躲闪时扣 1 HP！
	_spawn_fx_ring(origin + Vector3(0.0, 0.0, 0.2), Color(0.32, 0.92, 1.0), radius, 0.48)
	if player != null:
		var d: float = Vector2(player.global_position.x - origin.x, player.global_position.y - origin.y).length()
		if absf(d - radius * 0.65) <= 2.4:
			var k: Vector3 = (player.global_position - origin).normalized()
			player.take_damage(1, k, &"electric_ring")


## ── 6. 一次性回蓝能量珠（内爆后掉 3~4 颗）──
func _spawn_refill_orbs(centroid: Vector2, count: int) -> void:
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = Color(0.38, 0.96, 1.0)
	orb_mat.emission_enabled = true
	orb_mat.emission = Color(0.35, 0.95, 1.0)
	orb_mat.emission_energy_multiplier = 2.6
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	for i in range(count):
		var ang: float = TAU * float(i) / maxf(1.0, float(count)) + 0.4
		var pos := Vector2(
			clampf(centroid.x + cos(ang) * 1.9, ARENA_MIN_X + 1.5, ARENA_MAX_X - 1.5),
			clampf(centroid.y + sin(ang) * 1.9, ARENA_MIN_Y + 1.5, ARENA_MAX_Y - 1.5)
		)
		var m := MeshInstance3D.new()
		m.mesh = sm
		m.position = Vector3(pos.x, pos.y, 0.16)
		m.set_surface_override_material(0, orb_mat)
		dynamic_root.add_child(m)
		_refill_orbs.append({"node": m, "pos": pos, "vel": Vector2(cos(ang), sin(ang)) * 3.8, "life": 12.0})


func _tick_refill_orbs(delta: float) -> void:
	var p2 := Vector2(player.global_position.x, player.global_position.y) if player != null else Vector2.ZERO
	for i in range(_refill_orbs.size() - 1, -1, -1):
		var item: Dictionary = _refill_orbs[i]
		var m := item["node"] as MeshInstance3D
		var life: float = float(item["life"]) - delta
		if life <= 0.0 or not is_instance_valid(m):
			if is_instance_valid(m):
				m.queue_free()
			_refill_orbs.remove_at(i)
			continue
		var pos: Vector2 = item["pos"]
		var vel: Vector2 = (item["vel"] as Vector2).move_toward(Vector2.ZERO, 4.5 * delta)
		if player != null and p2.distance_to(pos) <= 3.8:
			vel = (p2 - pos).normalized() * 11.0
		pos += vel * delta
		m.position = Vector3(pos.x, pos.y, 0.16)
		if player != null and p2.distance_to(pos) <= 0.95:
			player.collect_energy_orb(30.0)
			m.queue_free()
			_refill_orbs.remove_at(i)
			continue
		item["pos"] = pos
		item["vel"] = vel
		item["life"] = life
		_refill_orbs[i] = item


## ── 7. 几何工具（线段求交 / 点在多边形内 / 距离 / 质心 / 面积）──
func _segment_intersection(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Dictionary:
	var r: Vector2 = b - a
	var s: Vector2 = d - c
	var denom: float = r.cross(s)
	if absf(denom) < 0.0001:
		return {"hit": false, "point": Vector2.ZERO}
	var qp: Vector2 = c - a
	var t: float = qp.cross(s) / denom
	var u: float = qp.cross(r) / denom
	if t >= 0.0 and t <= 1.0 and u >= 0.0 and u <= 1.0:
		return {"hit": true, "point": a + r * t}
	return {"hit": false, "point": Vector2.ZERO}


func _point_in_polygon(pt: Vector2, poly: Array[Vector2]) -> bool:
	var inside: bool = false
	var n: int = poly.size()
	var j: int = n - 1
	for i in range(n):
		var pi: Vector2 = poly[i]
		var pj: Vector2 = poly[j]
		if ((pi.y > pt.y) != (pj.y > pt.y)):
			var x_inter: float = (pj.x - pi.x) * (pt.y - pi.y) / (pj.y - pi.y) + pi.x
			if pt.x < x_inter:
				inside = not inside
		j = i
	return inside


func _dist_point_to_segment(pt: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var l2: float = ab.length_squared()
	if l2 < 0.00001:
		return pt.distance_to(a)
	var t: float = clampf((pt - a).dot(ab) / l2, 0.0, 1.0)
	return pt.distance_to(a + ab * t)


func _dist_point_to_polygon(pt: Vector2, poly: Array[Vector2]) -> float:
	var best: float = 99999.0
	var n: int = poly.size()
	for i in range(n):
		var d: float = _dist_point_to_segment(pt, poly[i], poly[(i + 1) % n])
		if d < best:
			best = d
	return best


func _polygon_centroid(poly: Array[Vector2]) -> Vector2:
	if poly.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for p in poly:
		sum += p
	return sum / float(poly.size())


func _polygon_area(poly: Array[Vector2]) -> float:
	var n: int = poly.size()
	if n < 3:
		return 0.0
	var sum: float = 0.0
	for i in range(n):
		var p1: Vector2 = poly[i]
		var p2: Vector2 = poly[(i + 1) % n]
		sum += p1.cross(p2)
	return absf(sum) * 0.5


## ── 8. VFX、重开与 HUD ──
func _spawn_fx_ring(world_pos: Vector3, color: Color, target_radius: float, duration: float) -> void:
	var m := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.78
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 8
	m.mesh = tm
	m.position = world_pos
	m.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	m.set_surface_override_material(0, mat)
	dynamic_root.add_child(m)
	_fx_rings.append({"node": m, "mat": mat, "t": 0.0, "dur": duration, "r": target_radius, "col": color})


func _tick_fx_rings(delta: float) -> void:
	for i in range(_fx_rings.size() - 1, -1, -1):
		var r: Dictionary = _fx_rings[i]
		var node := r["node"] as MeshInstance3D
		var t: float = float(r["t"]) + delta
		var dur: float = float(r["dur"])
		if t >= dur or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_fx_rings.remove_at(i)
			continue
		var p: float = t / dur
		var sc: float = lerpf(0.35, float(r["r"]), p)
		node.scale = Vector3(sc, sc, 1.0)
		var mat := r["mat"] as StandardMaterial3D
		var col: Color = r["col"]
		mat.albedo_color = Color(col.r, col.g, col.b, (1.0 - p) * 0.9)
		r["t"] = t
		_fx_rings[i] = r


func _on_boss_hp_changed(_hp_left: int, _max_hp_val: int, _phase_val: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase == 2:
		spawn_p2_vacuum_bubbles()
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	hide_vacuum_bubbles()
	clear_cable()
	for moth in _moths:
		if is_instance_valid(moth):
			moth.queue_free()
	_moths.clear()
	_show_toast("✓ 渊核母茧敞开化作温柔失重天灯！按 R 再战或右上角 [B] 撤离", Color(0.56, 1.0, 0.84))


func reset_fight() -> void:
	Engine.time_scale = 1.0
	clear_cable()
	clear_all_slag_orbs()
	hide_vacuum_bubbles()
	for moth in _moths:
		if is_instance_valid(moth):
			moth.queue_free()
	_moths.clear()
	for item in _refill_orbs:
		var m := item["node"] as MeshInstance3D
		if is_instance_valid(m):
			m.queue_free()
	_refill_orbs.clear()
	for proj in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(proj):
			proj.queue_free()
	for fx in _fx_rings:
		var n := fx["node"] as MeshInstance3D
		if is_instance_valid(n):
			n.queue_free()
	_fx_rings.clear()

	pin_settle_pending = false
	pin_settle_timer = 0.0
	cable_zap_count = 0
	loops_closed_count = 0
	empty_loops_rejected_count = 0
	pins_recycled_count = 0
	settle_cancelled_count = 0
	last_loop_damage = 0
	last_loop_slag_count = 0
	last_loop_had_boss = false
	last_loop_overcharged = false
	last_refill_orbs_spawned = 0
	moths_killed_count = 0
	pins_yanked_count = 0
	lt_tighten_count = 0
	_escape_hold_timer = 0.0
	_cable_zap_cd = 0.0

	if player != null:
		player.reset_for_playground(PLAYER_START_POS)
		player.gravity_strength = 0.0
		player.set_in_vacuum(false)
		player.flipper_override_active = true
		player.overcharge_energy = 100.0
		player.stats_changed.emit()

	if boss != null:
		boss.reset_boss(BOSS_START_POS)

	_spawn_slag_burst(INITIAL_SLAG_COUNT, BOSS_START_POS)
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重置！0.0g 增压封环舱 · Y 刹停落钉绕包母茧！", Color(1.0, 0.88, 0.34))


func _on_escape_entered(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = true
		_show_toast("已入高位气密门龛，按住 [B] 沉压 0.6s 撤离", Color(0.46, 0.96, 1.0))


func _on_escape_exited(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = false
		_escape_hold_timer = 0.0


func _escape_to_hub() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://scenes/proto_hub.tscn")


func _on_player_feedback(msg: String, accent_color: Color) -> void:
	if _suppress_no_oc_toast_timer > 0.0 and msg.contains("需要至少 1 格爆槽"):
		return
	_show_toast(msg, accent_color)


func _show_toast(msg: String, color: Color) -> void:
	if toast_label == null:
		return
	toast_label.text = msg
	toast_label.modulate = color
	_toast_timer = 2.6


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = maxf(0.05, duration)
	_shake_timer = maxf(_shake_timer, duration)


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var f: float = _shake_timer / maxf(0.05, _shake_duration)
		camera.position = Vector3(
			randf_range(-1.0, 1.0) * _shake_strength * f,
			11.0 + randf_range(-1.0, 1.0) * _shake_strength * f,
			32.5
		)
	else:
		camera.position = Vector3(0.0, 11.0, 32.5)
		_shake_strength = 0.0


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
	_pulse_flash_overlay(Color(0.92, 0.96, 1.0, 0.65), 0.30)


func _pulse_flash_overlay(color: Color, duration: float) -> void:
	if flash_overlay == null:
		return
	flash_overlay.color = color
	var tw := create_tween()
	tw.tween_property(flash_overlay, "color:a", 0.0, duration)


func _build_hp_pips() -> void:
	_hp_pips.clear()
	if hp_row == null:
		return
	for c in hp_row.get_children():
		c.queue_free()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 12)
		pip.color = Color(0.96, 0.42, 0.30)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_player_hud() -> void:
	if player == null:
		return
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.96, 0.42, 0.30) if i < player.hp else Color(0.16, 0.20, 0.26)
	if energy_bar != null:
		energy_bar.max_value = player.max_normal_energy
		energy_bar.value = player.normal_energy
	if energy_label != null:
		energy_label.text = "%d" % int(roundf(player.normal_energy))
	if overcharge_text != null:
		overcharge_text.text = "爆槽 %.1f / %d（LT 收束磁网）" % [player.overcharge_energy / 100.0, player.overcharge_max]
	if pin_status_label != null:
		var oc_tag: String = " ⚡过载+4" if loop_overcharged else ""
		var warn_tag: String = " ⚠受击!" if cable_warn_timer > 0.0 else ""
		pin_status_label.text = "铜钉 %d / %d · 缆长 %.1f / %.0fm%s%s" % [pins.size(), MAX_PINS, get_total_cable_length(), MAX_CABLE_LENGTH, oc_tag, warn_tag]
	if env_label != null:
		if player.in_vacuum:
			env_label.text = "环境：0.0g 真空！（无空气刹，请用 RB 喷气）"
			env_label.modulate = Color(0.84, 0.66, 1.0)
		else:
			env_label.text = "环境：0.0g 增压有空气（A 水母 / 按住 A 刹停）"
			env_label.modulate = Color(0.46, 0.96, 1.0)
	if state_label != null:
		state_label.text = "状态：%s" % player.get_state_label_text()


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	if boss_hp_bar != null:
		boss_hp_bar.max_value = float(boss.max_hp)
		boss_hp_bar.value = float(boss.hp)
	if boss_hp_text != null:
		boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss_phase_label != null:
		boss_phase_label.text = "P1 · 增压环绕" if boss.phase == 1 else "P2 · 局部真空气泡"
	if meta_slag_label != null:
		meta_slag_label.text = "渣团：%d · 电蛾：%d" % [_slag_orbs.size(), _moths.size()]
	if meta_loop_label != null:
		meta_loop_label.text = "闭环内爆：%d（上次 %d HP）" % [loops_closed_count, last_loop_damage]
	if boss_state_label != null:
		boss_state_label.text = boss.get_state_display_text()
	if retry_button != null:
		retry_button.text = "R 秒重打 (%d/%d)" % [boss.hp, boss.max_hp]


func _create_cjk_system_font() -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])
	return f


func _apply_cjk_system_font() -> void:
	if _sys_font == null:
		return
	for node in get_tree().get_nodes_in_group(&"cjk_label3d"):
		if node is Label3D:
			(node as Label3D).font = _sys_font
	var hud := get_node_or_null("HUD")
	if hud != null:
		_apply_font_recursive(hud)


func _apply_font_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).add_theme_font_override(&"font", _sys_font)
	for c in node.get_children():
		_apply_font_recursive(c)
