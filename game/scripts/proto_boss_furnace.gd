extends Node3D

## 11 · 三色夹炉 Boss（C-01 曜枢分选炉）舞台总控
## 场地：32.0m × 18.0m 0.5g 增压暖琥珀分选舱（X ∈ [-16, +16], Y ∈ [0, 18]）
## - 全程零赌博/扑克/麻将用语，仅 3 种色盲友好几何燃料芯 + 纯白万能芯
## - 左右两面锯齿白瓷安全防爆压壁（CrushingJawL / CrushingJawR）：
##   1) 三同相过压时自动合拢夹停鼓炉 1.8s（6/10 HP 夹伤 + 软甲连斩 3 HP/刀）
##   2) 平时轻推贴边龟缩的玩家（零伤柔和推回）
## - 地面排渣弹簧阀（SlagSpringValve）：按 B 黑铁球压阀把滞留地面的燃料芯弹飞到半空
## - 100% 复用标准 D-60 1.0s 真时停吞芯投炉（无任何独门长按 LB 规则）

const ARENA_MIN_X: float = -16.0
const ARENA_MAX_X: float = 16.0
const ARENA_CEIL_Y: float = 18.0
const CHAMBER_GRAVITY: float = 17.0 # 0.5g 增压分选舱

const JAW_IDLE_X: float = 14.75
const JAW_HALF_W: float = 0.78
const EDGE_CAMP_LIMIT_X: float = 13.6
const EDGE_CAMP_WAIT: float = 0.65

const SLAG_VALVE_HALF_W: float = 3.2
const CORE_FLOOR_Y: float = 0.48
const CORE_WALL_LIMIT_X: float = 14.0
const CORE_MAX_ACTIVE: int = 8
const CORE_DEFLECT_ANGLE_DEG: float = 35.0
const WHIP_CORE_REACH: float = 2.6

const PLAYER_START_POS := Vector3(-8.2, 0.85, 0.0)
const BOSS_START_POS := Vector3(4.2, 0.0, 0.0)


## 几何燃料芯（继承 EnemyProjectile，天然接入 D-60 标准 LB 1.0s 真时停吞弹；常态碰触不伤玩家！）
class FuelCore:
	extends EnemyProjectile

	signal core_swallowed(core_kind: int)
	signal core_fed_into_boss(core_kind: int, is_deflect: bool, boss_node: Node3D)

	var core_kind: int = 0
	var is_deflected: bool = false
	var arena_gravity: float = 17.0
	var bounce_count: int = 0
	var _swallow_reported: bool = false
	var _fed_done: bool = false
	var _visual_root: Node3D = null
	var _spin_rate: float = 2.2
	var _player_ref: Node3D = null
	var _boss_ref: Node3D = null

	func _ready() -> void:
		super._ready()
		can_swallow = true
		_life = 28.0
		add_to_group(&"fuel_cores")
		_build_visual()

	func _build_visual() -> void:
		if _visual_root != null:
			_visual_root.queue_free()
		_visual_root = BossFurnace.build_core_geometry(core_kind, 0.88)
		add_child(_visual_root)

		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.46
		col.shape = sph
		add_child(col)

	func get_core_kind() -> int:
		return core_kind

	func set_refs(player_node: Node3D, boss_node: Node3D) -> void:
		_player_ref = player_node
		_boss_ref = boss_node

	## X/J 抽出：0.5g 沿 ~35° 仰角弧线投炉；0.0g 失重直接直线射向炉体！
	func deflect_toward(target_pos: Vector3, angle_deg: float = CORE_DEFLECT_ANGLE_DEG) -> void:
		is_deflected = true
		is_player_reflected = true
		is_reflected = true
		damage = BossFurnace.DEFLECT_CORE_DAMAGE
		hit_source = &"core_deflect"
		_life = 4.0
		if arena_gravity <= 0.05:
			var straight: Vector3 = target_pos - global_position
			straight.z = 0.0
			if straight.length_squared() < 0.04:
				straight = Vector3.RIGHT
			velocity = straight.normalized() * 15.5
		else:
			var dx: float = target_pos.x - global_position.x
			var sign_x: float = 1.0 if dx >= 0.0 else -1.0
			var dist_x: float = maxf(2.0, absf(dx))
			var theta: float = deg_to_rad(angle_deg)
			var speed: float = sqrt(dist_x * arena_gravity / maxf(0.2, sin(2.0 * theta)))
			speed = clampf(speed, 11.5, 22.0)
			velocity = Vector3(sign_x * cos(theta) * speed, sin(theta) * speed, 0.0)
		_spin_rate = 10.5

	func pop_airborne(drift_target_x: float = -3.0) -> void:
		if is_deflected:
			return
		var dx: float = clampf(drift_target_x - global_position.x, -6.0, 6.0)
		velocity.x = dx * 0.85
		velocity.y = randf_range(5.8, 7.6) if arena_gravity <= 0.05 else randf_range(9.2, 11.8)
		global_position.y = maxf(global_position.y, CORE_FLOOR_Y + 0.14)
		_spin_rate = 5.5

	func _physics_process(delta: float) -> void:
		if is_queued_for_deletion():
			return
		_life -= delta
		if _life <= 0.0:
			queue_free()
			return

		if _visual_root != null:
			_visual_root.rotation.z += delta * _spin_rate

		if arena_gravity > 0.05:
			velocity.y -= arena_gravity * delta
		global_position += velocity * delta
		global_position.z = 0.0

		# 地面与墙面物理弹性反弹（绝不出界）
		if global_position.y < CORE_FLOOR_Y:
			global_position.y = CORE_FLOOR_Y
			if absf(velocity.y) > 2.2 or arena_gravity <= 0.05:
				velocity.y = -velocity.y * (0.72 if arena_gravity <= 0.05 else 0.48)
				velocity.x *= (0.94 if arena_gravity <= 0.05 else 0.80)
				bounce_count += 1
			else:
				velocity.y = 0.0
				velocity.x = move_toward(velocity.x, 0.0, 7.2 * delta)
		if global_position.x < -CORE_WALL_LIMIT_X:
			global_position.x = -CORE_WALL_LIMIT_X
			velocity.x = absf(velocity.x) * 0.65
		elif global_position.x > CORE_WALL_LIMIT_X:
			global_position.x = CORE_WALL_LIMIT_X
			velocity.x = -absf(velocity.x) * 0.65
		if global_position.y > 16.5:
			global_position.y = 16.5
			velocity.y = -absf(velocity.y) * 0.45

		# 若处于抽芯投射态且进入炉体判定区，立刻投炉结算（防穿透）
		if is_deflected and not _fed_done and _boss_ref != null and is_instance_valid(_boss_ref):
			var bc: Vector3 = _boss_ref.call("get_hit_center") as Vector3
			var bh: Vector2 = _boss_ref.call("get_hit_half_extents") as Vector2
			if absf(global_position.x - bc.x) <= bh.x + 0.55 and absf(global_position.y - bc.y) <= bh.y + 0.55:
				_fed_done = true
				core_fed_into_boss.emit(core_kind, true, _boss_ref)
				queue_free()

	## 覆写碰触：常态燃料芯零伤（可走、可砍、可弹阀、可 LB 吞咽）；抽芯投射态进炉结算！
	func _on_body_entered(body: Node3D) -> void:
		if is_queued_for_deletion():
			return
		if is_deflected:
			if not _fed_done and body.is_in_group(&"enemies") and body == _boss_ref:
				_fed_done = true
				core_fed_into_boss.emit(core_kind, true, body)
				queue_free()
			return
		if body.is_in_group(&"player") and body.has_method("receive_projectile"):
			var p := body as EevoPlayer
			if p != null and p._parry_window_timer > 0.0 and not p.has_swallowed_projectile:
				var handled: String = String(p.receive_projectile(self))
				if handled == "parried":
					_swallow_reported = true
					core_swallowed.emit(core_kind)
					queue_free()
			# 非弹反碰触绝不伤害 eevo！

	func _exit_tree() -> void:
		# 兜底捕捉：若由 EevoPlayer._check_projectile_parry() 直接吞咽销毁，仍准确回传几何形状 ID
		if not _swallow_reported and not is_deflected and _player_ref != null and is_instance_valid(_player_ref):
			var p := _player_ref as EevoPlayer
			if p != null and p.has_swallowed_projectile and p.global_position.distance_to(global_position) <= 2.6:
				_swallow_reported = true
				core_swallowed.emit(core_kind)


## 地面低矮地渣浪（严守 D-87：can_parry=false、can_swallow=false，彻底不可弹反，只能按 A 跳躲！）
class SlagGroundWave:
	extends EnemyProjectile

	var _pulse_time: float = 0.0
	var _wave_mesh: MeshInstance3D = null

	func _init() -> void:
		can_parry = false
		can_swallow = false
		damage = 1

	func _ready() -> void:
		super._ready()
		can_parry = false
		can_swallow = false
		_life = 4.2
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.22, 0.72, 1.2)
		col.shape = box
		add_child(col)

		var dir_sign: float = 1.0 if velocity.x >= 0.0 else -1.0
		_wave_mesh = MeshInstance3D.new()
		_wave_mesh.name = "OrbMesh"
		var prism := PrismMesh.new()
		prism.left_to_right = 0.25 if dir_sign >= 0.0 else 0.75
		prism.size = Vector3(1.25, 0.78, 0.92)
		_wave_mesh.mesh = prism
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.44, 0.12, 0.94)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.34, 0.06)
		mat.emission_energy_multiplier = 2.6
		_wave_mesh.set_surface_override_material(0, mat)
		add_child(_wave_mesh)

		var crest := MeshInstance3D.new()
		var cbm := BoxMesh.new()
		cbm.size = Vector3(0.18, 0.68, 1.02)
		crest.mesh = cbm
		crest.position = Vector3(dir_sign * 0.26, -0.02, 0.04)
		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.albedo_color = Color(1.0, 0.94, 0.74)
		crest.set_surface_override_material(0, cmat)
		add_child(crest)

	func _physics_process(delta: float) -> void:
		_pulse_time += delta
		position += velocity * delta
		position.z = 0.0
		if _wave_mesh != null:
			_wave_mesh.scale.y = 0.92 + sin(_pulse_time * 24.0) * 0.09
		_life -= delta
		if _life <= 0.0 or absf(position.x) > 15.8:
			queue_free()


@onready var camera: Camera3D = $Camera3D
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossFurnace = $BossFurnace
@onready var decor_root: Node3D = $ChamberDecor
@onready var parts_root: Node3D = $FurnaceParts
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
@onready var slots_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/SlotsStatusLabel
@onready var jaw_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/JawStatusLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var priority_banner_label: Label = $HUD/PriorityBanner/Panel/BannerLabel

# 环境兼容状态（D-85 / D-92）
var chamber_gravity: float = CHAMBER_GRAVITY
var chamber_in_vacuum: bool = false

# 对外可读状态（供冒烟测试与 HUD 查验）
var jaws_clamping: bool = false
var jaw_clamp_timer: float = 0.0
var jaw_l_x: float = -JAW_IDLE_X
var jaw_r_x: float = JAW_IDLE_X
var jaw_clamp_count: int = 0
var edge_nudges_count: int = 0
var valve_pops_count: int = 0
var cores_deflected_count: int = 0
var swallowed_core_kind: int = -1
var d60_core_feeds_count: int = 0
var opening_demo_played: bool = false

var _prev_retry_down: bool = false
var _prev_attack_down: bool = false
var _prev_ultimate_down: bool = false
var _prev_iron_down: bool = false
var _prev_player_swallowing: bool = false
var _pending_restore_oc: float = -1.0
var _attack_cd: float = 0.0
var _valve_cd: float = 0.0
var _edge_camp_timer: float = 0.0
var _edge_nudge_cd: float = 0.0
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _hitstop_active: bool = false
var _anim_time: float = 0.0
var _base_cam_pos := Vector3(0.0, 8.6, 27.2)

var _jaw_l_node: Node3D
var _jaw_r_node: Node3D
var _jaw_mat: StandardMaterial3D
var _valve_node: Node3D
var _valve_plate: MeshInstance3D
var _valve_glow_mat: StandardMaterial3D
var _demo_root: Node3D
var _bg_gears: Array[Node3D] = []
var _active_cores: Array[FuelCore] = []
var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	child_entered_tree.connect(_on_child_entered_tree)

	_build_warm_amber_chamber()
	_build_crushing_jaws()
	_build_slag_spring_valve()
	_build_hp_pips()
	_apply_cjk_system_font()

	if player != null:
		player.gravity_strength = CHAMBER_GRAVITY
		player.in_vacuum = false
		player.collision_mask = 1
		player.audio_chime = audio_chime
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_show_toast)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if boss != null:
		boss.audio_chime = audio_chime
		boss.set_player_ref(player)
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.slots_changed.connect(_on_boss_slots_changed)
		boss.core_eject_requested.connect(_on_core_eject_requested)
		boss.cannon_orb_requested.connect(_on_cannon_orb_requested)
		boss.slag_wave_requested.connect(_on_slag_wave_requested)
		boss.dual_slag_wave_requested.connect(_on_dual_slag_wave_requested)
		boss.triple_same_triggered.connect(_on_triple_same_triggered)
		boss.swallow_intercept_triple_triggered.connect(_on_swallow_intercept_triple_triggered)
		boss.clamp_window_started.connect(_on_clamp_window_started)
		boss.rising_chain_triggered.connect(_on_rising_chain_triggered)
		boss.mismatch_resolved.connect(_on_mismatch_resolved)
		boss.slot_3_rejected.connect(_on_slot_3_rejected)
		boss.pressure_ruptured.connect(_on_pressure_ruptured)
		boss.boss_feedback.connect(_show_toast)
		boss.camera_shake_requested.connect(_on_camera_shake)
		boss.hitstop_requested.connect(_on_hitstop)
		boss.defeated_signal.connect(_on_boss_defeated)
		boss.wake_up()

	if retry_button != null:
		retry_button.pressed.connect(reset_fight)

	if camera != null:
		camera.position = _base_cam_pos
		camera.rotation = Vector3.ZERO
		camera.fov = 42.0

	_demo_root = Node3D.new()
	_demo_root.name = "OpeningDemoFX"
	add_child(_demo_root)

	set_chamber_gravity(CHAMBER_GRAVITY)
	set_vacuum_mode(false)
	_spawn_opening_cores()
	_start_opening_demo()
	_refresh_player_hud()
	_refresh_boss_hud()


## 环境兼容接口（D-85 / D-92）：调节舱室重力（单位 m/s²；0.0 = 失重，17.0 = 0.5g，34.0 = 1.0g）
func set_chamber_gravity(g: float) -> void:
	chamber_gravity = maxf(0.0, g)
	if player != null:
		player.gravity_strength = chamber_gravity
	if boss != null:
		boss.arena_gravity = chamber_gravity
	for c in _active_cores:
		if c != null and is_instance_valid(c):
			c.arena_gravity = chamber_gravity
	_refresh_player_hud()


## 环境兼容接口（D-85 / D-79 / D-92）：切换舱室真空模式
func set_vacuum_mode(vac: bool) -> void:
	chamber_in_vacuum = vac
	if player != null:
		if player.has_method("set_in_vacuum"):
			player.set_in_vacuum(vac)
		else:
			player.in_vacuum = vac
	_refresh_player_hud()


func _env_badge_text() -> String:
	var g_ratio: float = chamber_gravity / 34.0
	var g_label: String = "0.0g 失重" if g_ratio <= 0.02 else ("%.2fg" % g_ratio if absf(g_ratio - 0.5) > 0.05 and absf(g_ratio - 1.0) > 0.05 else ("0.5g" if absf(g_ratio - 0.5) <= 0.05 else "1.0g"))
	return "%s · %s" % [g_label, "真空" if chamber_in_vacuum else "增压"]


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0 and toast_label != null:
			toast_label.text = ""
	if _attack_cd > 0.0:
		_attack_cd = maxf(0.0, _attack_cd - delta)
	if _valve_cd > 0.0:
		_valve_cd = maxf(0.0, _valve_cd - delta)
	if _edge_nudge_cd > 0.0:
		_edge_nudge_cd = maxf(0.0, _edge_nudge_cd - delta)

	# R 键秒重打
	var r_down: bool = Input.is_physical_key_pressed(KEY_R)
	if r_down and not _prev_retry_down:
		reset_fight()
		_prev_retry_down = r_down
		return
	_prev_retry_down = r_down

	# 拦截 LT/Q 万能芯灌炉（父节点先于 EevoPlayer 执行，避免同时触发默认大招）
	var holding_ult: bool = Input.is_action_pressed(&"ultimate")
	var just_ult: bool = (not _prev_ultimate_down) and (holding_ult or Input.is_action_just_pressed(&"ultimate"))
	_prev_ultimate_down = holding_ult
	if just_ult and player != null and player.overcharge_energy >= EevoPlayer.ULTIMATE_COST - 0.001 and not player.has_swallowed_projectile and player.current_state != EevoPlayer.MoveState.RESPAWN:
		if trigger_lt_wild_core():
			_pending_restore_oc = maxf(0.0, player.overcharge_energy - EevoPlayer.ULTIMATE_COST)
			player.overcharge_energy = 0.0
			call_deferred("_restore_player_overcharge")

	# 追踪 D-60 吞芯状态
	var now_swallowing: bool = player != null and player.has_swallowed_projectile
	if now_swallowing and not _prev_player_swallowing:
		_on_player_entered_swallow()
	_prev_player_swallowing = now_swallowing

	if now_swallowing:
		_update_camera_shake(delta)
		return

	# X/J 抽飞地面几何芯（~35° 投炉，3 HP）
	var atk_down: bool = Input.is_action_pressed(&"attack")
	var just_atk: bool = (not _prev_attack_down) and (atk_down or Input.is_action_just_pressed(&"attack"))
	_prev_attack_down = atk_down
	if just_atk and _attack_cd <= 0.0 and player != null and not player.is_parry_whiff_locked():
		if _try_whip_deflect_core():
			_attack_cd = EevoPlayer.ATTACK_COOLDOWN

	# B 黑铁球压排渣弹簧阀弹起滞留芯
	var iron_down: bool = player != null and player.is_holding_iron_ball()
	var just_iron: bool = iron_down and not _prev_iron_down
	_prev_iron_down = iron_down
	if just_iron and _is_player_on_slag_valve():
		trigger_slag_spring_valve()
	elif iron_down and player != null and player.is_on_floor() and _valve_cd <= 0.0 and _is_player_on_slag_valve() and _has_floor_stranded_core():
		trigger_slag_spring_valve()

	_prune_core_list()
	_check_swallowed_core_hits()
	_update_crushing_jaws(delta)
	_update_valve_visuals(delta)
	_update_bg_gears(delta)
	_update_camera_shake(delta)
	_refresh_boss_hud()


func _restore_player_overcharge() -> void:
	if _pending_restore_oc >= 0.0 and player != null:
		player.overcharge_energy = _pending_restore_oc
		_pending_restore_oc = -1.0
		player.stats_changed.emit()
		_refresh_player_hud()


## LT 爆槽直灌纯白万能芯（耗 1 格爆槽）
func trigger_lt_wild_core() -> bool:
	if boss == null or boss.is_defeated:
		return false
	var res: StringName = boss.trigger_lt_wild_inject()
	if res == &"":
		return false
	_spawn_burst_ring(boss.get_hit_center() + Vector3(0.0, 0.0, 0.9), Color(0.95, 0.98, 1.0), 3.6, 0.34)
	return true


## ── 场地几何搭建（32m × 18m 暖琥珀工业分选舱）──
func _build_warm_amber_chamber() -> void:
	if decor_root == null:
		return

	var rib_mat := StandardMaterial3D.new()
	rib_mat.albedo_color = Color(0.24, 0.17, 0.10)
	rib_mat.metallic = 0.56
	rib_mat.roughness = 0.48

	var brass_rail_mat := StandardMaterial3D.new()
	brass_rail_mat.albedo_color = Color(0.76, 0.56, 0.22)
	brass_rail_mat.metallic = 0.80
	brass_rail_mat.roughness = 0.30

	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.82, 0.44)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.68, 0.22)
	lamp_mat.emission_energy_multiplier = 1.4

	# 背景工业铜肋拱梁
	for rx in [-12.0, -6.0, 0.0, 6.0, 12.0]:
		var pillar := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.72, 18.0, 0.9)
		pillar.mesh = pm
		pillar.position = Vector3(rx, 9.0, -3.6)
		pillar.set_surface_override_material(0, rib_mat)
		decor_root.add_child(pillar)

		var sconce := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.42, 0.95, 0.25)
		sconce.mesh = sm
		sconce.position = Vector3(rx, 11.4, -3.05)
		sconce.set_surface_override_material(0, lamp_mat)
		decor_root.add_child(sconce)

	# 鼓炉水平雪橇滑轨
	for rz in [-0.72, 0.72]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(22.0, 0.14, 0.24)
		rail.mesh = rm
		rail.position = Vector3(1.2, 0.07, rz)
		rail.set_surface_override_material(0, brass_rail_mat)
		decor_root.add_child(rail)

	# 埋地黄铜导压管（视觉连接排渣弹簧阀 → 全场地面格栅，解释为何压阀弹起全厅芯）
	var manifold := MeshInstance3D.new()
	var mfm := BoxMesh.new()
	mfm.size = Vector3(22.0, 0.08, 0.36)
	manifold.mesh = mfm
	manifold.position = Vector3(0.0, 0.03, 1.32)
	manifold.set_surface_override_material(0, brass_rail_mat)
	decor_root.add_child(manifold)

	# 远景缓转离心大飞轮（烘托工业机械舱纵深）
	_bg_gears.clear()
	var gear_configs: Array[Dictionary] = [
		{"pos": Vector3(-8.6, 10.6, -4.15), "r": 3.4},
		{"pos": Vector3(9.4, 9.8, -4.20), "r": 3.9},
	]
	for cfg in gear_configs:
		var pivot := Node3D.new()
		pivot.position = cfg["pos"] as Vector3
		decor_root.add_child(pivot)
		var r_val: float = float(cfg["r"])
		var rim := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = r_val - 0.32
		tm.outer_radius = r_val
		tm.rings = 28
		tm.ring_segments = 8
		rim.mesh = tm
		rim.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		rim.set_surface_override_material(0, rib_mat)
		pivot.add_child(rim)
		for s in range(4):
			var spoke := MeshInstance3D.new()
			var spm := BoxMesh.new()
			spm.size = Vector3(r_val * 1.92, 0.24, 0.22)
			spoke.mesh = spm
			spoke.rotation = Vector3(0.0, 0.0, float(s) * PI * 0.25)
			spoke.set_surface_override_material(0, rib_mat)
			pivot.add_child(spoke)
		_bg_gears.append(pivot)

	# 暖琥珀天窗斜光束（柔和氛围纵深，不遮前景）
	var beam_mat := StandardMaterial3D.new()
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.albedo_color = Color(1.0, 0.80, 0.40, 0.045)
	for bx in [-7.5, 1.5, 9.0]:
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.2, 22.0, 0.1)
		beam.mesh = bm
		beam.position = Vector3(bx, 9.5, -2.6)
		beam.rotation = Vector3(0.0, 0.0, -0.22)
		beam.set_surface_override_material(0, beam_mat)
		decor_root.add_child(beam)


func _update_bg_gears(delta: float) -> void:
	for i in range(_bg_gears.size()):
		var g: Node3D = _bg_gears[i]
		if g != null:
			var speed: float = (0.14 if i == 0 else -0.11) * (1.55 if (boss != null and boss.phase == 2 and not boss.is_defeated) else (0.15 if (boss != null and boss.is_defeated) else 1.0))
			g.rotation.z += delta * speed


## 搭建左右锯齿白瓷安全防爆压壁（三同相合夹鼓炉 1.8s + 防止贴边龟缩）
func _build_crushing_jaws() -> void:
	_jaw_mat = StandardMaterial3D.new()
	_jaw_mat.albedo_color = Color(0.93, 0.94, 0.96)
	_jaw_mat.roughness = 0.26
	_jaw_mat.metallic = 0.08

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.84, 0.60, 0.22)
	brass_mat.metallic = 0.78
	brass_mat.roughness = 0.30

	_jaw_l_node = _create_single_jaw("CrushingJawL", 1.0, brass_mat)
	_jaw_r_node = _create_single_jaw("CrushingJawR", -1.0, brass_mat)
	_jaw_l_node.position = Vector3(-JAW_IDLE_X, 2.2, 0.0)
	_jaw_r_node.position = Vector3(JAW_IDLE_X, 2.2, 0.0)


func _create_single_jaw(node_name: String, inward_sign: float, brass_mat: StandardMaterial3D) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	root.add_to_group(&"crushing_jaws")
	parts_root.add_child(root)

	var slab := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(JAW_HALF_W * 2.0, 4.4, 2.2)
	slab.mesh = sm
	slab.set_surface_override_material(0, _jaw_mat)
	root.add_child(slab)

	# 面向内侧的白瓷锯齿
	for i in range(4):
		var tooth := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.0
		tm.bottom_radius = 0.42
		tm.height = 0.68
		tm.radial_segments = 4
		tooth.mesh = tm
		tooth.rotation = Vector3(0.0, 0.0, -inward_sign * PI * 0.5)
		tooth.position = Vector3(inward_sign * (JAW_HALF_W + 0.30), -1.45 + float(i) * 0.96, 0.0)
		tooth.set_surface_override_material(0, _jaw_mat)
		root.add_child(tooth)

	# 后方黄铜液压连杆
	var rod := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.22
	rm.bottom_radius = 0.22
	rm.height = 10.0
	rod.mesh = rm
	rod.rotation = Vector3(0.0, 0.0, PI * 0.5)
	rod.position = Vector3(-inward_sign * 5.6, 0.0, 0.0)
	rod.set_surface_override_material(0, brass_mat)
	root.add_child(rod)

	return root


## 搭建地面排渣弹簧阀（B 黑铁球按压弹起所有滞留地面的燃料芯）
func _build_slag_spring_valve() -> void:
	_valve_node = Node3D.new()
	_valve_node.name = "SlagSpringValve"
	_valve_node.add_to_group(&"slag_spring_valves")
	_valve_node.position = Vector3(-4.2, 0.0, 0.0)
	parts_root.add_child(_valve_node)

	_valve_glow_mat = StandardMaterial3D.new()
	_valve_glow_mat.albedo_color = Color(0.96, 0.72, 0.22)
	_valve_glow_mat.metallic = 0.68
	_valve_glow_mat.roughness = 0.28
	_valve_glow_mat.emission_enabled = true
	_valve_glow_mat.emission = Color(1.0, 0.66, 0.16)
	_valve_glow_mat.emission_energy_multiplier = 0.75

	_valve_plate = MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(SLAG_VALVE_HALF_W * 2.0, 0.22, 2.0)
	_valve_plate.mesh = pm
	_valve_plate.position = Vector3(0.0, 0.11, 0.0)
	_valve_plate.set_surface_override_material(0, _valve_glow_mat)
	_valve_node.add_child(_valve_plate)

	# 两侧黄铜导压弹簧圈提示（纯粹视觉机械感）
	var coil_mat := StandardMaterial3D.new()
	coil_mat.albedo_color = Color(0.55, 0.42, 0.22)
	coil_mat.metallic = 0.8
	coil_mat.roughness = 0.35
	for cx in [-2.2, 2.2]:
		var coil := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.30
		tm.outer_radius = 0.40
		coil.mesh = tm
		coil.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		coil.position = Vector3(cx, 0.05, 0.0)
		coil.set_surface_override_material(0, coil_mat)
		_valve_node.add_child(coil)

	var lbl := Label3D.new()
	lbl.position = Vector3(0.0, 0.58, 1.1)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font = _sys_font
	lbl.font_size = 20
	lbl.pixel_size = 0.01
	lbl.outline_size = 5
	lbl.outline_modulate = Color(0.05, 0.04, 0.03, 0.95)
	lbl.modulate = Color(1.0, 0.86, 0.42)
	lbl.text = "B 压阀弹芯"
	_valve_node.add_child(lbl)


func _spawn_opening_cores() -> void:
	spawn_fuel_core(BossFurnace.CORE_ORANGE_TRI, Vector3(-5.8, 1.4, 0.0), Vector3(-1.2, 2.0, 0.0))
	spawn_fuel_core(BossFurnace.CORE_ORANGE_TRI, Vector3(-3.0, 1.8, 0.0), Vector3(-0.8, 2.6, 0.0))
	spawn_fuel_core(BossFurnace.CORE_CYAN_HEX, Vector3(-0.8, 2.1, 0.0), Vector3(-1.4, 1.8, 0.0))


## 开场 1.4s 无害视觉演示：4 颗光点沿 35° 抛物线滑向进料漏斗 + 压壁轻颤示意合夹（不改血量与槽位）
func _start_opening_demo() -> void:
	if _demo_root == null or opening_demo_played:
		return
	opening_demo_played = true
	var p_start := Vector3(-4.2, 1.0, 0.8)
	var p_end: Vector3 = (boss.global_position + Vector3(-2.45, 1.85, 0.8)) if boss != null else Vector3(1.75, 1.85, 0.8)
	for i in range(4):
		var dot := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.32
		dot.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.82, 0.28, 0.90)
		dot.set_surface_override_material(0, mat)
		_demo_root.add_child(dot)
		dot.global_position = p_start
		var delay: float = float(i) * 0.18
		var tw := dot.create_tween()
		tw.tween_interval(delay)
		tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(dot):
				return
			var mid: Vector3 = p_start.lerp(p_end, t)
			mid.y += sin(t * PI) * 2.2
			dot.global_position = mid
			mat.albedo_color.a = (1.0 - t * 0.75) * 0.92
		, 0.0, 1.0, 0.78)
		tw.tween_callback(dot.queue_free)

	# 压壁无害干式小合拢试机（只动 0.75m 立即弹回，一眼看懂左右压壁能合夹！）
	jaw_l_x = -JAW_IDLE_X + 0.75
	jaw_r_x = JAW_IDLE_X - 0.75
	_spawn_burst_ring(Vector3(-JAW_IDLE_X + 1.3, 2.2, 0.6), Color(1.0, 0.92, 0.76), 1.6, 0.35)
	_spawn_burst_ring(Vector3(JAW_IDLE_X - 1.3, 2.2, 0.6), Color(1.0, 0.92, 0.76), 1.6, 0.35)


func spawn_fuel_core(kind: int, origin: Vector3, launch_vel: Vector3) -> FuelCore:
	_prune_core_list()
	if _active_cores.size() >= CORE_MAX_ACTIVE:
		var oldest: FuelCore = _active_cores.pop_front()
		if oldest != null and is_instance_valid(oldest):
			oldest.queue_free()

	var core := FuelCore.new()
	core.core_kind = kind
	core.arena_gravity = chamber_gravity
	core.velocity = launch_vel
	core.set_refs(player, boss)
	core.core_swallowed.connect(_on_fuel_core_swallowed)
	core.core_fed_into_boss.connect(_on_fuel_core_fed_into_boss)
	add_child(core)
	core.global_position = Vector3(origin.x, origin.y, 0.0)
	_active_cores.append(core)
	return core


func get_active_cores() -> Array[FuelCore]:
	_prune_core_list()
	return _active_cores.duplicate()


func _prune_core_list() -> void:
	var kept: Array[FuelCore] = []
	for c in _active_cores:
		if c != null and is_instance_valid(c) and not c.is_queued_for_deletion():
			kept.append(c)
	_active_cores = kept


func _has_floor_stranded_core() -> bool:
	for c in _active_cores:
		if c != null and is_instance_valid(c) and not c.is_deflected and c.global_position.y <= CORE_FLOOR_Y + 0.35:
			return true
	return false


func _is_player_on_slag_valve() -> bool:
	if player == null or _valve_node == null:
		return false
	return absf(player.global_position.x - _valve_node.position.x) <= SLAG_VALVE_HALF_W + 0.6 and player.global_position.y <= 2.4


## 触发地面排渣弹簧阀：弹起所有滞留地面的燃料芯！
func trigger_slag_spring_valve() -> int:
	_valve_cd = 0.72
	valve_pops_count += 1
	var popped: int = 0
	var target_x: float = player.global_position.x if player != null else -4.2
	for c in _active_cores:
		if c != null and is_instance_valid(c) and not c.is_deflected:
			c.pop_airborne(target_x)
			popped += 1
	if _valve_plate != null:
		_valve_plate.position.y = 0.36
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	_spawn_burst_ring(_valve_node.global_position + Vector3(0.0, 0.35, 0.5), Color(1.0, 0.80, 0.24), 3.0, 0.26)
	_show_toast("排渣弹簧阀弹出 %d 枚燃料芯！" % popped, Color(1.0, 0.84, 0.30))
	return popped


func _update_valve_visuals(delta: float) -> void:
	if _valve_plate != null:
		_valve_plate.position.y = move_toward(_valve_plate.position.y, 0.11, 2.2 * delta)
	if _valve_glow_mat != null:
		var ready_pulse: bool = _has_floor_stranded_core()
		_valve_glow_mat.emission_energy_multiplier = (0.95 + 0.55 * sin(_anim_time * 7.5)) if ready_pulse else 0.30


## X/J 抽飞近身几何燃料芯（~35° 投炉，3 HP）；退货窗贴炉时优先退第 3 槽，背对远处芯不误吸！
func _try_whip_deflect_core() -> bool:
	if player == null or boss == null or boss.is_defeated:
		return false
	if boss.slot_reject_active and absf(player.global_position.x - boss.global_position.x) <= BossFurnace.HIT_HALF_EXTENTS.x + 2.4:
		return false
	var p_pos := player.global_position
	var p_facing: float = player.facing if absf(player.facing) > 0.05 else 1.0
	var best: FuelCore = null
	var best_d: float = WHIP_CORE_REACH
	for c in _active_cores:
		if c == null or not is_instance_valid(c) or c.is_deflected:
			continue
		var d: float = p_pos.distance_to(c.global_position)
		if d > best_d:
			continue
		var dx_from_player: float = c.global_position.x - p_pos.x
		# 避免背向挥鞭时把身后远处的芯误吸投炉，但允许极近身重叠抽击
		if dx_from_player * p_facing < -0.55 and d > 1.05:
			continue
		best_d = d
		best = c
	if best == null:
		return false
	best.deflect_toward(boss.get_hit_center(), CORE_DEFLECT_ANGLE_DEG)
	cores_deflected_count += 1
	if audio_chime != null:
		audio_chime.play_whip_slash()
	_spawn_burst_ring(best.global_position + Vector3(0.0, 0.0, 0.4), BossFurnace.get_core_color(best.core_kind), 1.4, 0.18)
	_show_toast("抽飞【%s】35° 投炉！（3 伤）" % BossFurnace.get_core_name(best.core_kind), BossFurnace.get_core_color(best.core_kind))
	return true


func _on_child_entered_tree(node: Node) -> void:
	if node is EnemyProjectile and not (node is FuelCore) and not (node is SlagGroundWave):
		# 同步兜底一次，防止贴脸瞬发导致 call_deferred 错过首帧碰撞判定
		_tag_reflected_projectile(node)
		call_deferred("_tag_reflected_projectile", node)


func _tag_reflected_projectile(node: Node) -> void:
	if not is_instance_valid(node) or not (node is EnemyProjectile):
		return
	var proj := node as EnemyProjectile
	if proj.hit_source == &"swallow_shot" and not proj.has_meta(&"furnace_core_kind") and swallowed_core_kind >= 0:
		var kind: int = swallowed_core_kind
		proj.set_meta(&"furnace_core_kind", kind)
		swallowed_core_kind = -1
		var orb := proj.get_node_or_null("OrbMesh") as MeshInstance3D
		if orb != null:
			var mat := orb.get_surface_override_material(0) as StandardMaterial3D
			if mat != null:
				var col: Color = BossFurnace.get_core_color(kind)
				mat.albedo_color = col
				mat.emission = col
				mat.emission_energy_multiplier = 3.2


func _on_fuel_core_swallowed(core_kind: int) -> void:
	swallowed_core_kind = core_kind
	_show_toast("吞入【%s %s】！瞄准炉口反吐（第 3 槽同相截胡 +2 暴击！）" % [BossFurnace.get_core_symbol(core_kind), BossFurnace.get_core_name(core_kind)], BossFurnace.get_core_color(core_kind))


func _on_player_entered_swallow() -> void:
	if swallowed_core_kind >= 0:
		return
	# 兜底：检查同帧刚被 queue_free 的最近 FuelCore
	var best: FuelCore = null
	var best_d: float = 2.8
	for c in _active_cores:
		if c == null or not is_instance_valid(c):
			continue
		if c.is_queued_for_deletion() and not c.is_deflected:
			var d: float = player.global_position.distance_to(c.global_position)
			if d < best_d:
				best_d = d
				best = c
	if best != null:
		swallowed_core_kind = best.core_kind


## 监测标准吞弹反吐出的几何燃料芯进入分选炉体（标注 is_swallow_intercept=true 触发玉瓷截胡暴击！）
func _check_swallowed_core_hits() -> void:
	if boss == null or boss.is_defeated:
		return
	var bc: Vector3 = boss.get_hit_center()
	var bh: Vector2 = boss.get_hit_half_extents()
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if not (node is EnemyProjectile) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node is FuelCore or node is SlagGroundWave:
			continue
		var proj := node as EnemyProjectile
		if not proj.is_player_reflected or proj.hit_source != &"swallow_shot":
			continue
		if not proj.has_meta(&"furnace_core_kind"):
			continue
		if absf(proj.global_position.x - bc.x) <= bh.x + 0.65 and absf(proj.global_position.y - bc.y) <= bh.y + 0.65:
			var kind: int = int(proj.get_meta(&"furnace_core_kind"))
			d60_core_feeds_count += 1
			boss.feed_core(kind, 0, true)
			proj.queue_free()


func _on_fuel_core_fed_into_boss(core_kind: int, is_deflect: bool, _boss_node: Node3D) -> void:
	if boss == null or boss.is_defeated:
		return
	var impact_dmg: int = BossFurnace.DEFLECT_CORE_DAMAGE if is_deflect else 0
	boss.feed_core(core_kind, impact_dmg)


## ── 左右锯齿白瓷安全防爆压壁更新（合夹鼓炉 1.8s + 轻推贴边龟缩）──
func _update_crushing_jaws(delta: float) -> void:
	if jaws_clamping:
		jaw_clamp_timer = maxf(0.0, jaw_clamp_timer - delta)
		var bx: float = boss.global_position.x if boss != null else BOSS_START_POS.x
		var target_l: float = clampf(bx - BossFurnace.HIT_HALF_EXTENTS.x - JAW_HALF_W, -JAW_IDLE_X, bx - 1.5)
		var target_r: float = clampf(bx + BossFurnace.HIT_HALF_EXTENTS.x + JAW_HALF_W, bx + 1.5, JAW_IDLE_X)
		jaw_l_x = lerpf(jaw_l_x, target_l, minf(1.0, delta * 18.0))
		jaw_r_x = lerpf(jaw_r_x, target_r, minf(1.0, delta * 18.0))
		# 避免把主角夹死在墙缝里（柔和向上抛回安全空域）
		if player != null and player.global_position.y < 4.5:
			if absf(player.global_position.x - jaw_l_x) <= JAW_HALF_W + 0.65 or absf(player.global_position.x - jaw_r_x) <= JAW_HALF_W + 0.65:
				player.velocity.y = maxf(player.velocity.y, 10.5)
				player.velocity.x = -signf(player.global_position.x - bx) * 6.5
		if jaw_clamp_timer <= 0.0:
			jaws_clamping = false
	else:
		jaw_l_x = move_toward(jaw_l_x, -JAW_IDLE_X, 16.0 * delta)
		jaw_r_x = move_toward(jaw_r_x, JAW_IDLE_X, 16.0 * delta)
		# 防贴边龟缩：停在最外侧过久时轻推回中场（零扣血！）
		if player != null and boss != null and not boss.is_defeated and absf(player.global_position.x) > EDGE_CAMP_LIMIT_X and player.global_position.y < 4.8:
			_edge_camp_timer += delta
			if _edge_camp_timer >= EDGE_CAMP_WAIT and _edge_nudge_cd <= 0.0:
				_edge_camp_timer = 0.0
				_edge_nudge_cd = 1.25
				edge_nudges_count += 1
				var push_dir: float = -signf(player.global_position.x)
				player.velocity.x = push_dir * 9.5
				player.velocity.y = maxf(player.velocity.y, 4.2)
				if push_dir > 0.0:
					jaw_l_x = -JAW_IDLE_X + 1.35
				else:
					jaw_r_x = JAW_IDLE_X - 1.35
				_show_toast("防爆压壁提示：勿久贴边角（轻推回中场）", Color(0.95, 0.88, 0.72))
		else:
			_edge_camp_timer = 0.0

	if _jaw_l_node != null:
		_jaw_l_node.position.x = jaw_l_x
	if _jaw_r_node != null:
		_jaw_r_node.position.x = jaw_r_x


## ── Boss 信号响应 ──
func _on_core_eject_requested(core_kind: int, origin: Vector3, launch_vel: Vector3) -> void:
	spawn_fuel_core(core_kind, origin, launch_vel)


func _on_cannon_orb_requested(origin: Vector3, vel: Vector3) -> void:
	var proj := EnemyProjectile.new()
	proj.name = "FurnaceThermalOrb"
	proj.owner_enemy = boss
	proj.can_swallow = true
	proj.velocity = vel
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.34
	col.shape = sph
	proj.add_child(col)
	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var sm := SphereMesh.new()
	sm.radius = 0.34
	sm.height = 0.68
	orb.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.56, 0.14)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.08)
	mat.emission_energy_multiplier = 2.8
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)
	add_child(proj)
	proj.global_position = Vector3(origin.x, origin.y, 0.0)


func _on_slag_wave_requested(origin: Vector3, dir_x: float) -> void:
	var wave := SlagGroundWave.new()
	wave.name = "SlagGroundWave"
	wave.owner_enemy = boss
	wave.velocity = Vector3(dir_x * (11.2 if boss.phase == 2 else 8.8), 0.0, 0.0)
	add_child(wave)
	wave.global_position = Vector3(origin.x, origin.y, 0.0)


func _on_dual_slag_wave_requested(origin: Vector3) -> void:
	_on_slag_wave_requested(origin + Vector3(-2.1, 0.0, 0.0), -1.0)
	_on_slag_wave_requested(origin + Vector3(2.1, 0.0, 0.0), 1.0)


func _on_triple_same_triggered(core_kind: int, _clamp_damage: int, defer_for_phase: bool) -> void:
	if not defer_for_phase:
		jaws_clamping = true
		jaw_clamp_timer = BossFurnace.CLAMP_SOFT_ARMOR_DURATION
		jaw_clamp_count += 1
	else:
		# P1→P2 半血锁线：压壁先颤动预警，真正闭合等转阶段完结时由 clamp_window_started 精确触发！
		jaw_l_x = -JAW_IDLE_X + 1.4
		jaw_r_x = JAW_IDLE_X - 1.4
	_spawn_burst_ring(boss.get_hit_center() + Vector3(0.0, 0.0, 0.9), BossFurnace.get_core_color(core_kind), 5.2, 0.44)
	_trigger_flash(Color(1.0, 0.92, 0.66, 0.34))


func _on_swallow_intercept_triple_triggered(core_kind: int) -> void:
	_spawn_burst_ring(boss.get_hit_center() + Vector3(0.0, 0.0, 1.05), Color(0.54, 1.0, 0.96), 6.6, 0.50)
	_spawn_burst_ring(boss.get_hit_center() + Vector3(0.0, 0.0, 1.15), BossFurnace.get_core_color(core_kind), 4.4, 0.36)
	_trigger_flash(Color(0.86, 1.0, 0.98, 0.44))


func _on_clamp_window_started(duration: float) -> void:
	if not jaws_clamping:
		jaw_clamp_count += 1
	jaws_clamping = true
	jaw_clamp_timer = duration


func _on_rising_chain_triggered() -> void:
	_spawn_burst_ring(boss.get_hit_center() + Vector3(0.0, 0.0, 0.9), Color(1.0, 0.88, 0.28), 4.0, 0.36)
	_trigger_flash(Color(1.0, 0.86, 0.38, 0.22))


func _on_mismatch_resolved(_origin: Vector3) -> void:
	# 3 口槽窗齐冒黑烟柱（直观归因“混烧错配”）+ 朝玩家侧喷 1 道地渣浪
	var bx: float = boss.global_position.x if boss != null else 0.0
	for sx in [-0.96, 0.0, 0.96]:
		_spawn_smoke_puff(Vector3(bx + sx, 2.25, 1.45))
	var side: float = 1.0 if (player != null and player.global_position.x > bx + 0.35) else -1.0
	_on_slag_wave_requested(Vector3(bx + 2.2 * side, 0.35, 0.0), side)


func _spawn_smoke_puff(world_pos: Vector3) -> void:
	var puff := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.42
	sm.height = 0.84
	puff.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.18, 0.16, 0.15, 0.92)
	puff.set_surface_override_material(0, mat)
	add_child(puff)
	puff.global_position = world_pos
	var tw := puff.create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "global_position:y", world_pos.y + 3.2, 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(puff, "scale", Vector3(2.0, 2.0, 1.4), 0.72)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.72)
	tw.chain().tween_callback(puff.queue_free)


func _on_slot_3_rejected(core_kind: int, origin: Vector3) -> void:
	var bx: float = boss.global_position.x if boss != null else 0.0
	var side: float = 1.0 if (player != null and player.global_position.x > bx + 0.35) else -1.0
	spawn_fuel_core(core_kind, origin, Vector3(7.6 * side, 6.2, 0.0))


func _on_pressure_ruptured(origin: Vector3, complementary_kinds: Array) -> void:
	var bx: float = boss.global_position.x if boss != null else 0.0
	var side: float = 1.0 if (player != null and player.global_position.x > bx + 0.35) else -1.0
	_spawn_burst_ring(origin + Vector3(0.0, 0.0, 0.6), Color(1.0, 0.90, 0.32), 4.2, 0.38)
	for i in range(complementary_kinds.size()):
		var k: int = int(complementary_kinds[i])
		var vx: float = (4.2 + float(i) * 2.4) * side
		var vy: float = 8.4 + float(i % 2) * 1.4
		spawn_fuel_core(k, origin + Vector3(0.3 * float(i) * side, 0.2, 0.0), Vector3(vx, vy, 0.0))


func _on_boss_hp_changed(_hp_left: int, _max_hp_val: int, _phase_val: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(_new_phase: int) -> void:
	_trigger_flash(Color(1.0, 0.72, 0.22, 0.30))
	_refresh_boss_hud()


func _on_boss_slots_changed(_slots_copy: Array, _reject_active: bool, _reject_time_left: float) -> void:
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	jaws_clamping = false
	jaw_clamp_timer = 0.0
	if hall_light != null:
		hall_light.light_color = Color(0.84, 0.96, 0.86)
	_refresh_boss_hud()


## R 秒重打：彻底清空芯、压壁、投射物与 Engine.time_scale
func reset_fight() -> void:
	Engine.time_scale = 1.0
	jaws_clamping = false
	jaw_clamp_timer = 0.0
	jaw_l_x = -JAW_IDLE_X
	jaw_r_x = JAW_IDLE_X
	jaw_clamp_count = 0
	edge_nudges_count = 0
	valve_pops_count = 0
	cores_deflected_count = 0
	swallowed_core_kind = -1
	d60_core_feeds_count = 0
	_edge_camp_timer = 0.0
	_edge_nudge_cd = 0.0
	_valve_cd = 0.0
	_attack_cd = 0.0
	_pending_restore_oc = -1.0
	_prev_player_swallowing = false
	_prev_iron_down = false
	_prev_attack_down = false
	_prev_ultimate_down = false

	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(node):
			node.queue_free()
	_active_cores.clear()

	if hall_light != null:
		hall_light.light_color = Color(1.0, 0.88, 0.68)

	if _demo_root != null:
		for ch in _demo_root.get_children():
			ch.queue_free()

	if player != null:
		player.reset_for_playground(PLAYER_START_POS)
		player.gravity_strength = chamber_gravity
		if player.has_method("set_in_vacuum"):
			player.set_in_vacuum(chamber_in_vacuum)
		else:
			player.in_vacuum = chamber_in_vacuum

	if boss != null:
		boss.arena_gravity = chamber_gravity
		boss.reset_boss(BOSS_START_POS)

	if _jaw_l_node != null:
		_jaw_l_node.position.x = jaw_l_x
	if _jaw_r_node != null:
		_jaw_r_node.position.x = jaw_r_x

	_spawn_opening_cores()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重置曜枢分选炉（110 HP = 55 + 55）", Color(1.0, 0.86, 0.36))


## ── HUD & 视觉特效 ──
func _build_hp_pips() -> void:
	if hp_row == null:
		return
	for ch in hp_row.get_children():
		ch.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(26, 14)
		pip.color = Color(0.96, 0.42, 0.24)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_player_hud() -> void:
	if player == null:
		return
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.96, 0.42, 0.24) if i < player.hp else Color(0.18, 0.16, 0.15, 0.65)
	if energy_bar != null:
		energy_bar.max_value = player.max_normal_energy
		energy_bar.value = player.normal_energy
	if energy_label != null:
		energy_label.text = "%d" % int(round(player.normal_energy))
	if overcharge_text != null:
		overcharge_text.text = "爆槽 %.1f / %d（LT 万能芯）" % [player.overcharge_energy / 100.0, player.overcharge_max]
	if state_label != null:
		state_label.text = "状态：%s · %s" % [player.get_state_label_text(), _env_badge_text()]


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	if boss_hp_bar != null:
		boss_hp_bar.max_value = boss.max_hp
		boss_hp_bar.value = boss.hp
	if boss_hp_text != null:
		boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss_phase_label != null:
		boss_phase_label.text = "已停机 · 暖灯" if boss.is_defeated else ("P2 · 双筒增压" if boss.phase == 2 else "P1 · 稳压分选")
	if retry_button != null:
		retry_button.text = "R 秒重打 (%d/%d)" % [boss.hp, boss.max_hp]
	if slots_status_label != null:
		var slot_parts: PackedStringArray = PackedStringArray()
		for i in range(3):
			if i < boss.slots.size():
				slot_parts.append(BossFurnace.get_core_symbol(boss.slots[i]))
			else:
				slot_parts.append("□")
		var suffix: String = " [退芯 %.1fs]" % boss.slot_reject_timer if boss.slot_reject_active else ""
		slots_status_label.text = "槽窗：%s%s" % [" ".join(slot_parts), suffix]
	if jaw_status_label != null:
		if jaws_clamping or boss.clamp_vulnerable_timer > 0.0:
			jaw_status_label.text = "压壁：合夹软甲 %.1fs (3 HP/刀)" % maxf(jaw_clamp_timer, boss.clamp_vulnerable_timer)
		else:
			jaw_status_label.text = "压壁：待命（三同相合夹）"
	if boss_state_label != null:
		if boss.is_defeated:
			boss_state_label.text = "归位休息中"
		elif boss.state == BossFurnace.BossState.PRESSURE_LASER or boss.state == BossFurnace.BossState.PRESSURE_RUSH:
			boss_state_label.text = "高压冲锋！B+LB 裂阀"
		elif boss.state == BossFurnace.BossState.CLAMPED:
			boss_state_label.text = "双壁合夹软甲！"
		elif boss.state == BossFurnace.BossState.STUNNED:
			boss_state_label.text = "泄压硬直中"
		else:
			boss_state_label.text = "离心分选中"
	if priority_banner_label != null:
		if boss.is_defeated:
			priority_banner_label.text = "曜枢分选炉已停机归位 · 按 R 重打"
			priority_banner_label.modulate = Color(0.54, 0.96, 0.72)
		elif boss.slot_reject_active:
			priority_banner_label.text = "快！X/J 砍炉退掉第 3 槽，保住前 2 槽（%.1fs）" % boss.slot_reject_timer
			priority_banner_label.modulate = Color(1.0, 0.80, 0.28)
		elif boss.state == BossFurnace.BossState.PRESSURE_LASER or boss.state == BossFurnace.BossState.PRESSURE_RUSH:
			priority_banner_label.text = "红激光重冲！B+LB 震裂泄压阀喷出 3 颗新芯"
			priority_banner_label.modulate = Color(1.0, 0.44, 0.30)
		elif jaws_clamping or boss.clamp_vulnerable_timer > 0.0:
			priority_banner_label.text = "双壁合夹软甲！放心贴脸 X/J 连斩（3 伤/刀）"
			priority_banner_label.modulate = Color(0.46, 0.98, 0.94)
		else:
			priority_banner_label.text = "优先：X/J 抽燃料芯投炉（三同合夹 20~24 伤 / 升阶 12 伤）"
			priority_banner_label.modulate = Color(1.0, 0.90, 0.56)


func _show_toast(message: String, accent_color: Color = Color(1.0, 0.86, 0.34)) -> void:
	if toast_label == null:
		return
	toast_label.text = message
	toast_label.modulate = accent_color
	_toast_timer = 2.6


func _trigger_flash(col: Color) -> void:
	if flash_overlay == null:
		return
	flash_overlay.color = col
	var tw := create_tween()
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.30)


func _on_respawn_flash() -> void:
	_trigger_flash(Color(1.0, 0.88, 0.68, 0.45))


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = maxf(_shake_duration, duration)
	_shake_timer = maxf(_shake_timer, duration)


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var decay: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.position = _base_cam_pos + Vector3(
			randf_range(-1.0, 1.0) * _shake_strength * decay,
			randf_range(-1.0, 1.0) * _shake_strength * decay,
			0.0
		)
	else:
		_shake_strength = 0.0
		camera.position = _base_cam_pos


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or (player != null and player.has_swallowed_projectile):
		return
	_hitstop_active = true
	Engine.time_scale = 0.05
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_active = false
	if player == null or not player.has_swallowed_projectile:
		Engine.time_scale = 1.0


func _spawn_burst_ring(world_pos: Vector3, col: Color, target_scale: float, dur: float) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.45
	tm.outer_radius = 0.56
	tm.rings = 24
	tm.ring_segments = 8
	ring.mesh = tm
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(col.r, col.g, col.b, 0.92)
	ring.set_surface_override_material(0, mat)
	add_child(ring)
	ring.global_position = world_pos
	ring.scale = Vector3(0.3, 0.3, 0.3)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(target_scale, target_scale, 1.0), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(ring.queue_free)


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
	for node in find_children("*", "Label", true, false):
		(node as Label).add_theme_font_override("font", _sys_font)
	for node in find_children("*", "Button", true, false):
		(node as Button).add_theme_font_override("font", _sys_font)
