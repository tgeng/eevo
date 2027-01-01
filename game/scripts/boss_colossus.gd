class_name BossColossus
extends CharacterBody3D

## 15 · 拼船巨像 Boss（#9 镇核大巨像 — 真结局压轴）
## 150 HP = 50 (P1 烈焰护罩) + 50 (P2 三枚黄铜胸栓 · D-85 安全不变量) + 50 (P3 高重力压扁 + 红激光反制)
## - 独立史诗Boss（严禁继承 TestEnemy）
## - 形象：悬于黄金方舟摇篮之上的巨型瓷白鎏金三环冠守卫者，周围环绕先代 eevo 瓷盔残影
## - D-85 防跳过安全不变量：若玩家提前将舱室拖至 1.0g / 2.0g 高重力带，
##   裂壳后会触发 0.8s 剧震，将全部未拆黄铜胸栓震落到地面供 B 黑铁球砸碎，绝不跳过 pins_broken == 3！
## - 温和真结局：归零后不爆裂，化作宁静黄金摇篮光环，先代 eevo 瓷盔齐亮围绕静谧守护。

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal pins_changed(broken_count: int, total_count: int, on_floor: bool)
signal shroud_changed(active: bool, snuffed_by_vent: bool)
signal chest_shell_changed(cracked: bool, open: bool)
signal laser_sweep_state_changed(active: bool, parry_ready: bool)
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal defeated_signal
signal spawn_orb_requested(origin: Vector3, velocity: Vector3)
signal spawn_ground_waves_requested(origin_x: float)

enum BossState {
	DORMANT,
	INTRO_SHOWCASE,
	IDLE_HOVER,
	SOLAR_SWEEP_WINDUP,
	SOLAR_SWEEP_ACTIVE,
	MOLTEN_ORB_WINDUP,
	MOLTEN_ORB_FIRE,
	RED_LASER_WINDUP,
	RED_LASER_SWEEP,
	GRAVITY_CRUSH_WINDUP,
	D85_QUAKE,
	GRAVITY_SLAM_FALL,
	KNEEL_VULNERABLE,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 150
const PHASE_2_THRESHOLD: int = 100
const PHASE_3_THRESHOLD: int = 50
const TOTAL_PINS: int = 3

const WHIP_DAMAGE: int = 2
const LT_DAMAGE: int = 5
const SWALLOW_ORB_DAMAGE: int = 5
const IRON_BALL_DAMAGE: int = 4
const LASER_DEFLECT_DAMAGE: int = 12
const FLATTEN_SLAM_DAMAGE: int = 24
const THERMAL_CRACK_BONUS_DAMAGE: int = 8
const PIN_BREAK_DAMAGE: int = 12

const SHROUD_CHIP_MAX_HP: int = 12
const CHEST_SHELL_CHIP_MAX_HP: int = 12
const KNEEL_DURATION: float = 4.0
const D85_QUAKE_DURATION: float = 0.8
const FLATTEN_COOLDOWN: float = 6.0

const HOVER_Y_ZERO_G: float = 4.6
const HOVER_Y_HIGH_G: float = 3.2
const GROUND_Y: float = 0.0
const FLOOR_PIN_Y: float = 0.65
const FLOOR_PIN_SPACING: float = 3.2
const ARENA_PIN_MIN_X: float = -10.4
const ARENA_PIN_MAX_X: float = 10.4

const HIT_CENTER_OFFSET_Y: float = 2.65
const HIT_HALF_EXTENTS := Vector2(2.35, 2.75)

const INTRO_SHOWCASE_DUR: float = 1.45
const SOLAR_WINDUP_DUR: float = 0.85
const SOLAR_ACTIVE_DUR: float = 1.15
const SOLAR_BEAM_LEN: float = 19.0
const ORB_WINDUP_DUR: float = 0.42
const RED_LASER_WINDUP_DUR: float = 0.90
const RED_LASER_ACTIVE_DUR: float = 1.25
const RED_LASER_BEAM_LEN: float = 22.0
const LASER_PARRY_GRACE: float = 0.62
const GRAVITY_CRUSH_WINDUP_DUR: float = 0.68


## 黄铜胸栓实体（挂入 &"enemies" 以便 X/J / B 黑铁球 / D-60 / LT 直接击碎；stun_timer 常正防误伤玩家）
class ChestPinEntity extends Node3D:
	var pin_index: int = 0
	var hp: int = 4
	var max_hp: int = 4
	var is_defeated: bool = false
	var is_grabbed: bool = false
	var is_flung: bool = false
	var stun_timer: float = 999.0
	var is_parryable: bool = false
	var attack_weight: StringName = &"light"
	var on_floor: bool = false
	var is_falling_to_floor: bool = false
	var fall_vy: float = 0.0
	var floor_target_x: float = 0.0
	var chest_offset: Vector3 = Vector3.ZERO
	var on_broken_cb: Callable = Callable()

	var _mat: StandardMaterial3D
	var _glow_ring: MeshInstance3D
	var _flash_timer: float = 0.0
	var _anim: float = 0.0

	func _ready() -> void:
		add_to_group(&"colossus_chest_pins")
		add_to_group(&"enemies")
		_build_visual()

	func _build_visual() -> void:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.98, 0.76, 0.24)
		_mat.metallic = 0.85
		_mat.roughness = 0.22
		_mat.emission_enabled = true
		_mat.emission = Color(1.0, 0.78, 0.20)
		_mat.emission_energy_multiplier = 2.4

		var bolt := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.30
		cm.bottom_radius = 0.30
		cm.height = 1.05
		bolt.mesh = cm
		bolt.set_surface_override_material(0, _mat)
		add_child(bolt)

		var cap := MeshInstance3D.new()
		var capm := BoxMesh.new()
		capm.size = Vector3(0.76, 0.24, 0.76)
		cap.mesh = capm
		cap.position = Vector3(0.0, 0.48, 0.0)
		cap.set_surface_override_material(0, _mat)
		add_child(cap)

		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color = Color(1.0, 0.90, 0.34, 0.90)
		_glow_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.50
		tm.outer_radius = 0.64
		tm.rings = 28
		tm.ring_segments = 8
		_glow_ring.mesh = tm
		_glow_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		_glow_ring.set_surface_override_material(0, rmat)
		add_child(_glow_ring)

	func get_hit_center() -> Vector3:
		return global_position

	func get_hit_half_extents() -> Vector2:
		return Vector2(0.68, 0.72)

	func get_attack_weight() -> StringName:
		return &"light"

	func allows_safe_bounce() -> bool:
		return true

	func take_damage(amount: int, _hit_dir: Vector3 = Vector3.ZERO, _cause_stun: bool = false, _ignore_cd: bool = false, hit_source: StringName = &"") -> bool:
		if is_defeated or not visible:
			return false
		var dmg: int = maxi(1, amount)
		match hit_source:
			&"iron_ball", &"orange_bounce", &"heavy_slam", &"iron_smash":
				dmg = 4
			&"swallow_shot", &"lt_burst", &"ultimate_shockwave", &"ultimate_cannon", &"ultimate_meteor":
				dmg = 4
			&"whip", &"dash", &"stomp":
				dmg = 2
		hp = maxi(0, hp - dmg)
		_flash_timer = 0.16
		if hp <= 0:
			is_defeated = true
			visible = false
			if on_broken_cb.is_valid():
				on_broken_cb.call(pin_index, hit_source)
		return true

	func tick_visual(delta: float) -> void:
		if is_defeated or not visible:
			return
		_anim += delta
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if is_falling_to_floor:
			fall_vy -= 36.0 * delta
			global_position.y += fall_vy * delta
			global_position.x = move_toward(global_position.x, floor_target_x, 8.5 * delta)
			global_position.z = move_toward(global_position.z, 0.0, 8.0 * delta)
			rotation.z += delta * 5.2
			if global_position.y <= FLOOR_PIN_Y:
				global_position.y = FLOOR_PIN_Y
				global_position.x = floor_target_x
				global_position.z = 0.0
				fall_vy = 0.0
				is_falling_to_floor = false
				on_floor = true
				rotation.z = PI * 0.5
		if _mat != null:
			if _flash_timer > 0.0:
				_mat.emission = Color(1.0, 1.0, 1.0)
				_mat.emission_energy_multiplier = 4.2
			elif on_floor:
				_mat.emission = Color(1.0, 0.86, 0.24)
				_mat.emission_energy_multiplier = 2.6 + sin(_anim * 8.0) * 0.7
			else:
				_mat.emission = Color(1.0, 0.74, 0.18)
				_mat.emission_energy_multiplier = 2.0 + sin(_anim * 5.0) * 0.5
		if _glow_ring != null:
			var sc: float = 1.0 + sin(_anim * 7.0 + float(pin_index)) * 0.12
			_glow_ring.scale = Vector3(sc, sc, sc)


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

# 巨像核心状态（对外可读，供舞台总控、HUD、冒烟测试校验）
var state: BossState = BossState.DORMANT
var env_gravity_g: float = 0.0
var env_pressure: float = 1.0

var shroud_active: bool = true
var shroud_hp: int = SHROUD_CHIP_MAX_HP
var shroud_snuffed_by_vent: bool = false

var chest_shell_cracked: bool = false
var chest_open: bool = false
var chest_shell_hp: int = CHEST_SHELL_CHIP_MAX_HP
var thermal_shock_primed: bool = false
var pins_broken: int = 0
var pins_on_floor: bool = false
var d85_quake_triggered: bool = false
var d85_quake_timer: float = 0.0

var flatten_count: int = 0
var last_flatten_damage: int = 0
var kneel_timer: float = 0.0
var flatten_cooldown: float = 0.0

var laser_deflect_count: int = 0
var last_damage_dealt: int = 0
var last_damage_source: StringName = &""
var solar_sweeps_done: int = 0
var molten_orbs_fired: int = 0
var red_laser_sweeps_done: int = 0
var ground_waves_fired: int = 0
var red_laser_angle: float = PI
var red_laser_active: bool = false
var red_laser_parry_window: bool = false
var solar_beam_angle: float = PI
var victory_cradle_active: bool = false

var _player_ref: Node3D = null
var _home_pos := Vector3(3.2, HOVER_Y_ZERO_G, 0.0)
var _state_timer: float = 0.0
var _hurt_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _next_move_idx: int = 0
var _laser_deflected_this_sweep: bool = false
var _laser_hit_player_this_sweep: bool = false
var _solar_hit_player_this_sweep: bool = false
var _solar_sweep_start_angle: float = PI
var _solar_sweep_end_angle: float = PI
var _pin_release_pending: bool = false
var _orb_burst_left: int = 0
var _orb_burst_timer: float = 0.0
var _flatten_drop_offset_y: float = 0.0
var _steam_puff_timer: float = 0.0
var _anim_time: float = 0.0

var _chest_pins: Array[ChestPinEntity] = []
var _pins_root: Node3D = null

# 几何视觉节点
var _visual_root: Node3D
var _body_pivot: Node3D
var _porcelain_mat: StandardMaterial3D
var _gold_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _shroud_mat: StandardMaterial3D
var _laser_mat: StandardMaterial3D
var _solar_mat: StandardMaterial3D
var _cradle_mat: StandardMaterial3D
var _helmet_mat: StandardMaterial3D

var _halo_outer: MeshInstance3D
var _halo_mid: MeshInstance3D
var _halo_inner: MeshInstance3D
var _chest_door_l: MeshInstance3D
var _chest_door_r: MeshInstance3D
var _robe_l: MeshInstance3D
var _robe_r: MeshInstance3D
var _pin_beacons: Array[MeshInstance3D] = []
var _pin_beacon_mats: Array[StandardMaterial3D] = []
var _slam_ring: MeshInstance3D
var _slam_ring_mat: StandardMaterial3D
var _slam_ring_progress: float = 1.0
var _steam_puffs: Array[MeshInstance3D] = []
var _fire_shroud: Node3D
var _red_laser_beam: MeshInstance3D
var _red_laser_sight: MeshInstance3D
var _red_laser_sight_mat: StandardMaterial3D
var _solar_beam: MeshInstance3D
var _solar_sight: MeshInstance3D
var _solar_sight_mat: StandardMaterial3D
var _ark_cradle_ring: MeshInstance3D
var _helmet_orbit_root: Node3D
var _predecessor_helmets: Array[Node3D] = []
var _status_label: Label3D
var _sys_font: SystemFont


func _ready() -> void:
	add_to_group(&"enemies")
	axis_lock_linear_z = true
	_home_pos = Vector3(global_position.x, HOVER_Y_ZERO_G, 0.0)
	global_position.z = 0.0
	_init_font()
	_build_collider()
	_build_visuals()
	_build_chest_pins()
	_update_visual_states(0.016)


func _init_font() -> void:
	_sys_font = SystemFont.new()
	_sys_font.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])


func _build_collider() -> void:
	var col := CollisionShape3D.new()
	col.name = "BodyCollider"
	var box := BoxShape3D.new()
	box.size = Vector3(4.6, 5.2, 2.2)
	col.shape = box
	col.position = Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)
	add_child(col)
	collision_layer = 1
	collision_mask = 1


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_visual_root.add_child(_body_pivot)

	_porcelain_mat = StandardMaterial3D.new()
	_porcelain_mat.albedo_color = Color(0.95, 0.96, 0.98)
	_porcelain_mat.roughness = 0.28
	_porcelain_mat.metallic = 0.14

	_gold_mat = StandardMaterial3D.new()
	_gold_mat.albedo_color = Color(0.94, 0.74, 0.28)
	_gold_mat.metallic = 0.88
	_gold_mat.roughness = 0.22
	_gold_mat.emission_enabled = true
	_gold_mat.emission = Color(0.96, 0.72, 0.20)
	_gold_mat.emission_energy_multiplier = 0.55

	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(1.0, 0.68, 0.16)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(1.0, 0.62, 0.12)
	_eye_mat.emission_energy_multiplier = 3.0

	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(1.0, 0.44, 0.14)
	_core_mat.emission_enabled = true
	_core_mat.emission = Color(1.0, 0.36, 0.10)
	_core_mat.emission_energy_multiplier = 2.6

	_shroud_mat = StandardMaterial3D.new()
	_shroud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shroud_mat.albedo_color = Color(1.0, 0.42, 0.08, 0.58)
	_shroud_mat.emission_enabled = true
	_shroud_mat.emission = Color(1.0, 0.34, 0.06)
	_shroud_mat.emission_energy_multiplier = 3.2

	_cradle_mat = StandardMaterial3D.new()
	_cradle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cradle_mat.albedo_color = Color(1.0, 0.86, 0.38, 0.82)
	_cradle_mat.emission_enabled = true
	_cradle_mat.emission = Color(1.0, 0.82, 0.30)
	_cradle_mat.emission_energy_multiplier = 2.4

	_helmet_mat = StandardMaterial3D.new()
	_helmet_mat.albedo_color = Color(0.92, 0.94, 0.98)
	_helmet_mat.roughness = 0.30
	_helmet_mat.emission_enabled = true
	_helmet_mat.emission = Color(0.42, 0.88, 0.96)
	_helmet_mat.emission_energy_multiplier = 0.65

	# 巨像瓷白躯干与核心
	var torso := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 1.65
	tm.bottom_radius = 1.18
	tm.height = 3.1
	tm.radial_segments = 24
	torso.mesh = tm
	torso.position = Vector3(0.0, 2.35, -0.15)
	torso.set_surface_override_material(0, _porcelain_mat)
	_body_pivot.add_child(torso)

	# 胸腔暗核
	var core := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.98
	cm.height = 1.96
	core.mesh = cm
	core.position = Vector3(0.0, 2.45, 0.65)
	core.set_surface_override_material(0, _core_mat)
	_body_pivot.add_child(core)

	# 可对开瓷白胸门（热震裂壳后向左右滑开露出 3 枚黄铜胸栓！）
	var door_m := BoxMesh.new()
	door_m.size = Vector3(1.18, 2.05, 0.42)
	_chest_door_l = MeshInstance3D.new()
	_chest_door_l.mesh = door_m
	_chest_door_l.position = Vector3(-0.60, 2.45, 1.38)
	_chest_door_l.set_surface_override_material(0, _porcelain_mat)
	_body_pivot.add_child(_chest_door_l)

	_chest_door_r = MeshInstance3D.new()
	_chest_door_r.mesh = door_m
	_chest_door_r.position = Vector3(0.60, 2.45, 1.38)
	_chest_door_r.set_surface_override_material(0, _porcelain_mat)
	_body_pivot.add_child(_chest_door_r)

	# 钟罩皇冠头 + 鎏金肩甲 + 单眸
	var head := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.72
	hm.bottom_radius = 1.28
	hm.height = 1.55
	hm.radial_segments = 24
	head.mesh = hm
	head.position = Vector3(0.0, 4.48, 0.05)
	head.set_surface_override_material(0, _porcelain_mat)
	_body_pivot.add_child(head)

	var eye := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = 0.42
	em.height = 0.84
	eye.mesh = em
	eye.position = Vector3(0.0, 4.28, 1.05)
	eye.set_surface_override_material(0, _eye_mat)
	_body_pivot.add_child(eye)

	var sh_m := BoxMesh.new()
	sh_m.size = Vector3(1.18, 1.48, 1.55)
	for side in [-1.0, 1.0]:
		var sh := MeshInstance3D.new()
		sh.mesh = sh_m
		sh.position = Vector3(side * 2.15, 3.25, -0.05)
		sh.rotation = Vector3(0.0, 0.0, side * 0.22)
		sh.set_surface_override_material(0, _gold_mat)
		_body_pivot.add_child(sh)

	# 巨像洁白瓷殿长袍裙摆（exp-21 标志剪影，真结局时缓缓展平成黄金摇篮底座！）
	var robe_m := BoxMesh.new()
	robe_m.size = Vector3(1.18, 2.25, 0.52)
	_robe_l = MeshInstance3D.new()
	_robe_l.mesh = robe_m
	_robe_l.position = Vector3(-1.35, 0.92, -0.25)
	_robe_l.rotation = Vector3(0.0, 0.0, -0.18)
	_robe_l.set_surface_override_material(0, _porcelain_mat)
	_body_pivot.add_child(_robe_l)

	_robe_r = MeshInstance3D.new()
	_robe_r.mesh = robe_m
	_robe_r.position = Vector3(1.35, 0.92, -0.25)
	_robe_r.rotation = Vector3(0.0, 0.0, 0.18)
	_robe_r.set_surface_override_material(0, _porcelain_mat)
	_body_pivot.add_child(_robe_r)

	# 胸口 3 枚图形提醒灯（白=稳固 → 橙闪=破防待拆 → 暗=已拆！）
	_pin_beacons.clear()
	_pin_beacon_mats.clear()
	var beacon_m := SphereMesh.new()
	beacon_m.radius = 0.18
	beacon_m.height = 0.36
	for bi in range(TOTAL_PINS):
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.95, 0.98, 1.0)
		bmat.emission_enabled = true
		bmat.emission = Color(0.90, 0.96, 1.0)
		bmat.emission_energy_multiplier = 1.6
		var beacon := MeshInstance3D.new()
		beacon.mesh = beacon_m
		beacon.position = Vector3((float(bi) - 1.0) * 0.72, 3.62, 1.38)
		beacon.set_surface_override_material(0, bmat)
		_body_pivot.add_child(beacon)
		_pin_beacons.append(beacon)
		_pin_beacon_mats.append(bmat)

	# 钟冠鎏金尖戟（强化“神圣殿堂”轮廓）
	var spire_m := CylinderMesh.new()
	spire_m.top_radius = 0.04
	spire_m.bottom_radius = 0.16
	spire_m.height = 1.15
	for side in [-1.0, 0.0, 1.0]:
		var sp := MeshInstance3D.new()
		sp.mesh = spire_m
		sp.position = Vector3(side * 0.56, 5.45 if side == 0.0 else 5.20, 0.02)
		sp.rotation = Vector3(0.0, 0.0, side * -0.22)
		sp.set_surface_override_material(0, _gold_mat)
		_body_pivot.add_child(sp)

	# 压扁冲击光环与破防金色暖雾
	_slam_ring_mat = StandardMaterial3D.new()
	_slam_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_slam_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slam_ring_mat.albedo_color = Color(1.0, 0.86, 0.28, 0.0)
	_slam_ring = _make_torus(1.4, 1.85, _slam_ring_mat, Vector3(0.0, 0.28, 0.0))
	_slam_ring.visible = false
	_visual_root.add_child(_slam_ring)

	_steam_puffs.clear()
	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.albedo_color = Color(1.0, 0.92, 0.62, 0.42)
	var puff_m := SphereMesh.new()
	puff_m.radius = 0.36
	puff_m.height = 0.72
	for pi in range(6):
		var puff := MeshInstance3D.new()
		puff.mesh = puff_m
		puff.set_surface_override_material(0, puff_mat)
		puff.visible = false
		_visual_root.add_child(puff)
		_steam_puffs.append(puff)

	# 三重鎏金同心冠环
	_halo_outer = _make_torus(3.45, 3.72, _gold_mat, Vector3(0.0, 3.35, -0.95))
	_halo_mid = _make_torus(2.65, 2.86, _gold_mat, Vector3(0.0, 3.65, -0.70))
	_halo_inner = _make_torus(1.88, 2.04, _gold_mat, Vector3(0.0, 4.48, -0.35))
	_body_pivot.add_child(_halo_outer)
	_body_pivot.add_child(_halo_mid)
	_body_pivot.add_child(_halo_inner)

	# Phase 1 烈焰护罩（破口抽风/真空立刻熄灭！）
	_fire_shroud = Node3D.new()
	_fire_shroud.name = "FireShroud"
	_fire_shroud.position = Vector3(0.0, 2.85, 0.0)
	_body_pivot.add_child(_fire_shroud)
	var sh_ring := _make_torus(2.75, 3.25, _shroud_mat, Vector3.ZERO)
	_fire_shroud.add_child(sh_ring)
	var sh_ring2 := _make_torus(2.35, 2.72, _shroud_mat, Vector3.ZERO)
	sh_ring2.rotation = Vector3(0.65, 0.45, 0.0)
	_fire_shroud.add_child(sh_ring2)
	var ember_m := SphereMesh.new()
	ember_m.radius = 0.34
	ember_m.height = 0.68
	for i in range(6):
		var emb := MeshInstance3D.new()
		emb.mesh = ember_m
		var ang: float = TAU * float(i) / 6.0
		emb.position = Vector3(cos(ang) * 3.05, sin(ang) * 2.55, 0.4)
		emb.set_surface_override_material(0, _shroud_mat)
		_fire_shroud.add_child(emb)

	# Phase 1 日冕扫射光束（全向旋转对齐 dir，含预警细瞄准线！）
	_solar_mat = StandardMaterial3D.new()
	_solar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_solar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_solar_mat.albedo_color = Color(1.0, 0.72, 0.16, 0.78)
	_solar_beam = MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(SOLAR_BEAM_LEN, 0.68, 0.42)
	_solar_beam.mesh = sbm
	_solar_beam.set_surface_override_material(0, _solar_mat)
	_solar_beam.visible = false
	_visual_root.add_child(_solar_beam)

	_solar_sight_mat = StandardMaterial3D.new()
	_solar_sight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_solar_sight_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_solar_sight_mat.albedo_color = Color(1.0, 0.88, 0.36, 0.65)
	_solar_sight = MeshInstance3D.new()
	var ssm := BoxMesh.new()
	ssm.size = Vector3(SOLAR_BEAM_LEN, 0.12, 0.18)
	_solar_sight.mesh = ssm
	_solar_sight.set_surface_override_material(0, _solar_sight_mat)
	_solar_sight.visible = false
	_visual_root.add_child(_solar_sight)

	# Phase 3 D-83 红色激光核扫射束（全向旋转严格对齐 ray dir，含细锁定准线！）
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.albedo_color = Color(1.0, 0.12, 0.10, 0.90)
	_red_laser_beam = MeshInstance3D.new()
	var lbm := BoxMesh.new()
	lbm.size = Vector3(RED_LASER_BEAM_LEN, 0.58, 0.46)
	_red_laser_beam.mesh = lbm
	_red_laser_beam.set_surface_override_material(0, _laser_mat)
	_red_laser_beam.visible = false
	_visual_root.add_child(_red_laser_beam)

	_red_laser_sight_mat = StandardMaterial3D.new()
	_red_laser_sight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_red_laser_sight_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_red_laser_sight_mat.albedo_color = Color(1.0, 0.18, 0.14, 0.85)
	_red_laser_sight = MeshInstance3D.new()
	var lsm := BoxMesh.new()
	lsm.size = Vector3(RED_LASER_BEAM_LEN, 0.14, 0.20)
	_red_laser_sight.mesh = lsm
	_red_laser_sight.set_surface_override_material(0, _red_laser_sight_mat)
	_red_laser_sight.visible = false
	_visual_root.add_child(_red_laser_sight)

	# 黄金摇篮光环（真结局转化主视觉，战斗期作为下方底座柔和发光）
	_ark_cradle_ring = _make_torus(3.9, 4.35, _cradle_mat, Vector3(0.0, 0.65, -0.6))
	_ark_cradle_ring.rotation = Vector3(PI * 0.42, 0.0, 0.0)
	_visual_root.add_child(_ark_cradle_ring)

	# 先代 eevo 瓷白头盔环绕群（真结局全部亮起暖金光！）
	_helmet_orbit_root = Node3D.new()
	_helmet_orbit_root.name = "PredecessorHelmets"
	_helmet_orbit_root.position = Vector3(0.0, 3.0, -0.4)
	_visual_root.add_child(_helmet_orbit_root)
	_predecessor_helmets.clear()
	var h_bell := CylinderMesh.new()
	h_bell.top_radius = 0.18
	h_bell.bottom_radius = 0.36
	h_bell.height = 0.48
	var h_rim := TorusMesh.new()
	h_rim.inner_radius = 0.28
	h_rim.outer_radius = 0.34
	h_rim.rings = 16
	h_rim.ring_segments = 8
	for i in range(8):
		var h_node := Node3D.new()
		var dome := MeshInstance3D.new()
		dome.mesh = h_bell
		dome.set_surface_override_material(0, _helmet_mat)
		h_node.add_child(dome)
		var rim := MeshInstance3D.new()
		rim.mesh = h_rim
		rim.position = Vector3(0.0, -0.18, 0.0)
		rim.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		rim.set_surface_override_material(0, _gold_mat)
		h_node.add_child(rim)
		var ang: float = TAU * float(i) / 8.0
		h_node.position = Vector3(cos(ang) * 5.6, sin(ang) * 3.1, sin(ang * 2.0) * 1.1)
		_helmet_orbit_root.add_child(h_node)
		_predecessor_helmets.append(h_node)

	_status_label = Label3D.new()
	_status_label.font = _sys_font
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.position = Vector3(0.0, 6.25, 0.6)
	_status_label.font_size = 30
	_status_label.pixel_size = 0.012
	_status_label.outline_size = 7
	_status_label.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	_status_label.modulate = Color(1.0, 0.90, 0.52)
	_status_label.add_to_group(&"cjk_label3d")
	_visual_root.add_child(_status_label)


func _make_torus(r_in: float, r_out: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = r_in
	t.outer_radius = r_out
	t.rings = 48
	t.ring_segments = 12
	inst.mesh = t
	inst.position = pos
	inst.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	inst.set_surface_override_material(0, mat)
	return inst


func _build_chest_pins() -> void:
	_pins_root = Node3D.new()
	_pins_root.name = "ChestPinsRoot"
	_pins_root.top_level = true
	add_child(_pins_root)
	_chest_pins.clear()

	var offsets: Array[Vector3] = [
		Vector3(-0.95, 2.55, 1.52),
		Vector3(0.0, 2.15, 1.56),
		Vector3(0.95, 2.55, 1.52),
	]
	for i in range(TOTAL_PINS):
		var pin := ChestPinEntity.new()
		pin.name = "ChestPin_%d" % i
		pin.pin_index = i
		pin.chest_offset = offsets[i]
		pin.on_broken_cb = _on_chest_pin_broken
		pin.visible = false
		_pins_root.add_child(pin)
		_chest_pins.append(pin)


func set_player_ref(p: Node3D) -> void:
	_player_ref = p


func wake_up() -> void:
	if state == BossState.DORMANT:
		state = BossState.INTRO_SHOWCASE
		_state_timer = INTRO_SHOWCASE_DUR
		_slam_ring_progress = 0.0
		if audio_chime != null:
			audio_chime.play_chime(2.2)


func reset_boss(start_pos: Vector3) -> void:
	_home_pos = Vector3(start_pos.x, HOVER_Y_ZERO_G, 0.0)
	global_position = _home_pos
	velocity = Vector3.ZERO
	hp = MAX_HP
	max_hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	is_grabbed = false
	is_flung = false
	stun_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"

	env_gravity_g = 0.0
	env_pressure = 1.0
	shroud_active = true
	shroud_hp = SHROUD_CHIP_MAX_HP
	shroud_snuffed_by_vent = false
	chest_shell_cracked = false
	chest_open = false
	chest_shell_hp = CHEST_SHELL_CHIP_MAX_HP
	thermal_shock_primed = false
	pins_broken = 0
	pins_on_floor = false
	d85_quake_triggered = false
	d85_quake_timer = 0.0
	_pin_release_pending = false

	flatten_count = 0
	last_flatten_damage = 0
	kneel_timer = 0.0
	flatten_cooldown = 0.0
	laser_deflect_count = 0
	last_damage_dealt = 0
	last_damage_source = &""
	solar_sweeps_done = 0
	molten_orbs_fired = 0
	red_laser_sweeps_done = 0
	ground_waves_fired = 0
	red_laser_angle = PI
	solar_beam_angle = PI
	red_laser_active = false
	red_laser_parry_window = false
	victory_cradle_active = false
	_laser_deflected_this_sweep = false
	_laser_hit_player_this_sweep = false
	_solar_hit_player_this_sweep = false
	_orb_burst_left = 0
	_orb_burst_timer = 0.0
	_flatten_drop_offset_y = 0.0
	_slam_ring_progress = 1.0
	_hurt_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_next_move_idx = 0
	state = BossState.IDLE_HOVER
	_state_timer = 1.0
	_body_pivot.scale = Vector3.ONE
	_body_pivot.rotation = Vector3.ZERO
	_body_pivot.position = Vector3.ZERO

	for i in range(_chest_pins.size()):
		var pin := _chest_pins[i]
		pin.hp = pin.max_hp
		pin.is_defeated = false
		pin.visible = false
		pin.on_floor = false
		pin.is_falling_to_floor = false
		pin.fall_vy = 0.0
		pin.rotation = Vector3.ZERO
		pin.global_position = global_position + pin.chest_offset

	_update_visual_states(0.016)
	hp_changed.emit(hp, max_hp, phase)
	pins_changed.emit(pins_broken, TOTAL_PINS, pins_on_floor)
	shroud_changed.emit(shroud_active, shroud_snuffed_by_vent)
	chest_shell_changed.emit(chest_shell_cracked, chest_open)


## 由舞台总控同步 RoomEnv 重力与气压（触发破口灭火、D-85 震栓、P3 高重力压扁！）
func apply_room_env(gravity_g: float, pressure: float) -> void:
	var prev_g: float = env_gravity_g
	env_gravity_g = gravity_g
	env_pressure = pressure

	if is_defeated:
		return

	# 破口真空/抽风（pressure <= 0.1）立即熄灭 Phase 1 烈焰护罩！
	if pressure <= 0.1 and shroud_active:
		snuff_fire_shroud(true)

	# D-85 安全不变量：在 Phase 2 且胸壳已裂、仍有未拆胸栓时切到 1.0g / 2.0g → 触发 0.8s 剧震震落胸栓！
	if phase == 2 and chest_open and pins_broken < TOTAL_PINS and gravity_g >= 0.85 and not pins_on_floor and not _pin_release_pending:
		start_d85_pin_quake()

	# Phase 3 大惩罚：切换至外环高重力带（≥ 0.85g）立即压扁巨像 24 HP + 4.0s 跪 crown！
	if phase == 3 and gravity_g >= 0.85 and flatten_cooldown <= 0.0 and state != BossState.GRAVITY_SLAM_FALL and state != BossState.KNEEL_VULNERABLE:
		if prev_g < 0.85 or global_position.y > 0.8:
			trigger_gravity_flatten()


## 熄灭 Phase 1 烈焰护罩（破口真空正解 OR 持久输出磨破）
func snuff_fire_shroud(by_vent: bool) -> void:
	if not shroud_active:
		return
	shroud_active = false
	shroud_hp = 0
	shroud_snuffed_by_vent = by_vent
	stun_timer = maxf(stun_timer, 1.4)
	if audio_chime != null:
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.32, 0.25)
	if by_vent:
		boss_feedback.emit("破口抽风！真空瞬间熄灭烈焰护罩 → 露出可热震外壳！", Color(0.54, 0.94, 1.0))
	else:
		boss_feedback.emit("烈焰护罩破裂！露出可热震外壳！", Color(1.0, 0.84, 0.34))
	shroud_changed.emit(shroud_active, shroud_snuffed_by_vent)


## 热震裂壳（ICE + FIRE 温差骤变开胸！露出 3 枚黄铜胸栓）
func trigger_thermal_shock() -> bool:
	if is_defeated:
		return false
	if phase == 1:
		if shroud_active:
			boss_feedback.emit("烈焰护罩未熄！先切 [2] 破口抽风灭火，再冷热骤变！", Color(1.0, 0.68, 0.28))
			return false
		thermal_shock_primed = true
		take_damage(THERMAL_CRACK_BONUS_DAMAGE, Vector3.UP, true, true, &"thermal_shock")
		boss_feedback.emit("热震蓄势！巨像外壳已裂纹，进 P2 将直接炸开胸舱！", Color(0.46, 0.94, 1.0))
		return true
	if phase == 2 and not chest_open:
		_open_chest_bay(true)
		return true
	return false


func _open_chest_bay(via_thermal: bool) -> void:
	if chest_open:
		return
	chest_shell_cracked = true
	chest_open = true
	chest_shell_hp = 0
	stun_timer = maxf(stun_timer, 1.2)
	if via_thermal:
		# 热震奖励 8 HP（严守 P2 下限 50，且不可跳过 pins_broken == 3！）
		_apply_raw_hp_damage(THERMAL_CRACK_BONUS_DAMAGE, &"thermal_shock")
	for i in range(_chest_pins.size()):
		var pin := _chest_pins[i]
		if not pin.is_defeated:
			pin.visible = true
			pin.on_floor = false
			pin.is_falling_to_floor = false
			pin.global_position = global_position + pin.chest_offset
	camera_shake_requested.emit(0.40, 0.28)
	hitstop_requested.emit(0.05)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	chest_shell_changed.emit(chest_shell_cracked, chest_open)

	# ★ D-85 安全不变量：若玩家提前把房间拖到 1.0g / 2.0g 高重力带，
	# 裂壳瞬间触发 0.8s 剧震，将 3 根黄铜胸栓全部震落到地面供 B 黑铁球砸碎！
	if env_gravity_g >= 0.85:
		start_d85_pin_quake()
	else:
		boss_feedback.emit("胸舱裂开！击碎 3 枚黄铜胸栓（0/3）· 或切外环高重力震落！", Color(1.0, 0.88, 0.32))


## 启动 D-85 0.8s 剧震，结束瞬间震落全部未拆胸栓到地面
func start_d85_pin_quake() -> void:
	if pins_broken >= TOTAL_PINS or pins_on_floor:
		return
	d85_quake_triggered = true
	d85_quake_timer = D85_QUAKE_DURATION
	_pin_release_pending = true
	state = BossState.D85_QUAKE
	stun_timer = maxf(stun_timer, D85_QUAKE_DURATION + 0.6)
	camera_shake_requested.emit(0.48, D85_QUAKE_DURATION)
	boss_feedback.emit("⚠ D-85 高重力剧震 0.8s！黄铜胸栓正在震落地面 → 用 [B] 黑铁球砸碎！", Color(1.0, 0.82, 0.24))


func _drop_unbroken_pins_to_floor() -> void:
	_pin_release_pending = false
	var target_idx: int = 0
	var unbroken_count: int = 0
	for pin in _chest_pins:
		if not pin.is_defeated:
			unbroken_count += 1
	var center_x: float = clampf(global_position.x, -5.5, 5.5)
	for pin in _chest_pins:
		if pin.is_defeated or pin.on_floor:
			continue
		var spread: float = (float(target_idx) - float(maxi(0, unbroken_count - 1)) * 0.5) * FLOOR_PIN_SPACING
		pin.floor_target_x = clampf(center_x + spread, ARENA_PIN_MIN_X, ARENA_PIN_MAX_X)
		pin.is_falling_to_floor = true
		pin.fall_vy = 2.5
		target_idx += 1
	pins_on_floor = true
	camera_shake_requested.emit(0.36, 0.22)
	if audio_chime != null:
		audio_chime.play_iron_clang()
	pins_changed.emit(pins_broken, TOTAL_PINS, pins_on_floor)
	boss_feedback.emit("胸栓已全部震落地面！滚 [B] 黑铁球逐一砸碎（%d/3）！" % pins_broken, Color(1.0, 0.90, 0.30))


func _on_chest_pin_broken(_pin_index: int, hit_source: StringName) -> void:
	pins_broken = mini(TOTAL_PINS, pins_broken + 1)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	camera_shake_requested.emit(0.34, 0.20)
	hitstop_requested.emit(0.05)
	_apply_raw_hp_damage(PIN_BREAK_DAMAGE, hit_source)
	pins_changed.emit(pins_broken, TOTAL_PINS, pins_on_floor)
	boss_feedback.emit("胸栓碎裂 %d / %d！（-%d HP）" % [pins_broken, TOTAL_PINS, PIN_BREAK_DAMAGE], Color(1.0, 0.92, 0.34))

	if pins_broken >= TOTAL_PINS and phase == 2:
		_enter_phase_3()


## Phase 3 大惩罚：外环高重力 1.0g / 2.0g 压扁巨像（24 HP + 4.0s 金冠跪地！）
func trigger_gravity_flatten() -> bool:
	if is_defeated or phase != 3:
		return false
	flatten_count += 1
	last_flatten_damage = FLATTEN_SLAM_DAMAGE
	flatten_cooldown = FLATTEN_COOLDOWN
	red_laser_active = false
	red_laser_parry_window = false
	is_telegraphing = false
	is_parryable = false
	laser_sweep_state_changed.emit(false, false)

	state = BossState.GRAVITY_SLAM_FALL
	var prev_y: float = global_position.y
	_state_timer = 0.25
	global_position.y = GROUND_Y
	_flatten_drop_offset_y = maxf(0.0, prev_y - GROUND_Y)
	_slam_ring_progress = 0.0
	kneel_timer = KNEEL_DURATION
	stun_timer = KNEEL_DURATION

	_apply_raw_hp_damage(FLATTEN_SLAM_DAMAGE, &"gravity_flatten")
	if not is_defeated:
		state = BossState.KNEEL_VULNERABLE
		_state_timer = KNEEL_DURATION
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	camera_shake_requested.emit(0.65, 0.42)
	hitstop_requested.emit(0.07)
	boss_feedback.emit("★ 高重力压扁！巨像重砸 -%d HP · 金冠跪地 4.0s 输出窗！" % FLATTEN_SLAM_DAMAGE, Color(1.0, 0.88, 0.26))
	return true


## 供外部 D-85 拼舱系统或舞台总控查询压扁冷却剩余秒数
func get_flatten_cooldown() -> float:
	return flatten_cooldown


## 供外部查询单行置顶优先指令（一眼明白此刻最该按什么！）
func get_priority_hint_text() -> String:
	if is_defeated:
		return "✓ 真结局「万船咬合大母钟」· 先代 eevo 瓷盔齐亮围绕（按 R 重温）"
	if phase == 1:
		if shroud_active:
			return "先按 [2]（或 Tab→2）甩进破口真空灭火！[LB] 吞熔核弹"
		return "火罩已熄！按 [T] 蓄冷热裂纹 → [LB] 吞弹 / [X] 打进 P2"
	if phase == 2:
		if not chest_open:
			return "按 [T] 冷热骤变炸开胸舱，露出 3 枚黄铜胸栓！"
		if pins_on_floor:
			return "滚 [B] 黑铁球压碎地面胸栓！（%d/3）" % pins_broken
		return "击碎 3 枚胸栓（%d/3）· 按 [3] 甩进外环震落地面用 [B] 砸！" % pins_broken
	if red_laser_active:
		return "⚠ 红激光锁定！[B+LB] 重钟弹反（-12 HP）或 [RB/RT] 高速甩脱！"
	if state == BossState.KNEEL_VULNERABLE:
		return "★ 金冠跪地 %.1fs！冲近用 [X/B/LT] 疯狂输出！" % kneel_timer
	if flatten_cooldown > 0.05:
		return "红激光按 [B+LB] 弹反（-12）· 压扁冷却 %.1fs（之后切离再回 [3]）" % flatten_cooldown
	return "切离再切回 [3] 外环 2.0g 压扁（-24 HP）· 红激光按 [B+LB]（-12）"


## 供舞台或测试直查当前未碎胸栓列表
func get_chest_pins() -> Array[ChestPinEntity]:
	return _chest_pins


func get_active_pin_count() -> int:
	var n: int = 0
	for p in _chest_pins:
		if not p.is_defeated and p.visible:
			n += 1
	return n


## 供舞台查询激光扫射与重钟弹反接口（D-83：红激光必须 B+LB 重钟弹反！）
func deflect_red_laser() -> bool:
	if is_defeated or phase != 3 or not red_laser_active or _laser_deflected_this_sweep:
		return false
	_laser_deflected_this_sweep = true
	laser_deflect_count += 1
	red_laser_active = false
	red_laser_parry_window = false
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	laser_sweep_state_changed.emit(false, false)
	_apply_raw_hp_damage(LASER_DEFLECT_DAMAGE, &"laser_deflect")
	stun_timer = maxf(stun_timer, 1.5)
	if not is_defeated:
		state = BossState.IDLE_HOVER
		_state_timer = 1.4
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	camera_shake_requested.emit(0.52, 0.28)
	hitstop_requested.emit(0.065)
	boss_feedback.emit("当——！B+LB 弹偏红激光反贯核心！-%d HP！" % LASER_DEFLECT_DAMAGE, Color(0.46, 0.98, 1.0))
	return true


## eevo_player.gd 原生重钟弹反回调（B+LB 命中红激光重威胁！）
func on_heavy_parried(_player_pos: Vector3, _aim_dir: Vector3) -> void:
	if phase == 3 and (red_laser_active or state == BossState.RED_LASER_WINDUP or state == BossState.RED_LASER_SWEEP):
		deflect_red_laser()
	else:
		stun_timer = maxf(stun_timer, 0.8)


## eevo_player.gd 原生轻弹反回调（遇红激光仅提示需 B+LB 重钟！）
func on_parried(_player_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if parry_tier == &"heavy":
		on_heavy_parried(_player_pos, Vector3.RIGHT)
	elif red_laser_active:
		boss_feedback.emit("D-83 红激光为重威胁！请按 [B+LB] 重钟弹反（12 HP）！", Color(1.0, 0.34, 0.26))


func get_hit_center() -> Vector3:
	var y_off: float = HIT_CENTER_OFFSET_Y * (0.58 if state == BossState.KNEEL_VULNERABLE else 1.0)
	return global_position + Vector3(0.0, y_off, 0.0)


func get_hit_half_extents() -> Vector2:
	if state == BossState.KNEEL_VULNERABLE:
		return Vector2(2.6, 1.65)
	return HIT_HALF_EXTENTS


func get_attack_weight() -> StringName:
	return attack_weight


func allows_safe_bounce() -> bool:
	return true


func take_damage(amount: int, _hit_dir: Vector3 = Vector3.ZERO, _cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated:
		return false
	if not ignore_cooldown and _hurt_cooldown > 0.0:
		return false

	# 规范化各反击来源伤害，严守文档数值表
	var dmg: int = maxi(1, amount)
	match hit_source:
		&"whip", &"dash", &"stomp":
			dmg = WHIP_DAMAGE
		&"swallow_shot":
			dmg = SWALLOW_ORB_DAMAGE
		&"lt_burst", &"ultimate_shockwave", &"ultimate_cannon", &"ultimate_meteor":
			dmg = LT_DAMAGE
		&"iron_ball", &"orange_bounce", &"heavy_slam":
			dmg = IRON_BALL_DAMAGE
		&"laser_deflect":
			dmg = LASER_DEFLECT_DAMAGE
		&"gravity_flatten":
			dmg = FLATTEN_SLAM_DAMAGE
		&"thermal_shock":
			dmg = THERMAL_CRACK_BONUS_DAMAGE

	_hurt_cooldown = 0.09 if not ignore_cooldown else 0.0
	_hurt_flash_timer = 0.14

	# 开场演出期间玩家提前挥击立刻切入战斗，不卡手感！
	if state == BossState.INTRO_SHOWCASE:
		state = BossState.IDLE_HOVER
		_state_timer = 0.65

	# Phase 1：允许持久 X/J 或 D-60 磨破火罩；破口抽风已直接灭火
	if phase == 1 and shroud_active:
		shroud_hp = maxi(0, shroud_hp - dmg)
		if shroud_hp <= 0:
			snuff_fire_shroud(false)

	# Phase 2：未开胸时持久输出也可震裂胸壳（防软锁）；热震 ICE+FIRE 一击必开！
	if phase == 2 and not chest_open:
		chest_shell_hp = maxi(0, chest_shell_hp - dmg)
		if chest_shell_hp <= 0:
			_open_chest_bay(false)

	return _apply_raw_hp_damage(dmg, hit_source)


func _apply_raw_hp_damage(dmg: int, hit_source: StringName) -> bool:
	if is_defeated:
		return false
	var prev_hp: int = hp
	var min_hp: int = 0
	if phase == 1:
		min_hp = PHASE_2_THRESHOLD
	elif phase == 2:
		min_hp = PHASE_3_THRESHOLD

	hp = maxi(min_hp, hp - dmg)
	last_damage_dealt = prev_hp - hp
	last_damage_source = hit_source
	hp_changed.emit(hp, max_hp, phase)

	if phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
	elif phase == 2 and hp <= PHASE_3_THRESHOLD and pins_broken >= TOTAL_PINS:
		_enter_phase_3()
	elif phase == 3 and hp <= 0:
		_enter_victory_cradle()
	return true


func _enter_phase_2() -> void:
	if phase >= 2:
		return
	phase = 2
	hp = PHASE_2_THRESHOLD
	if shroud_active:
		shroud_active = false
		shroud_hp = 0
		shroud_changed.emit(false, shroud_snuffed_by_vent)
	_hurt_cooldown = 0.35
	_next_move_idx = 0
	state = BossState.IDLE_HOVER
	_state_timer = 1.0
	is_telegraphing = false
	is_parryable = false
	red_laser_active = false
	attack_weight = &"light"
	stun_timer = 1.0
	phase_changed.emit(2)
	hp_changed.emit(hp, max_hp, phase)
	if thermal_shock_primed:
		thermal_shock_primed = false
		_open_chest_bay(true)
	else:
		boss_feedback.emit("P2（100 HP）：切换 [T] 冷热骤变震裂胸舱，露出 3 枚黄铜胸栓！", Color(0.46, 0.96, 1.0))


func _enter_phase_3() -> void:
	if phase >= 3:
		return
	phase = 3
	hp = mini(hp, PHASE_3_THRESHOLD)
	_hurt_cooldown = 0.35
	_next_move_idx = 0
	red_laser_active = false
	red_laser_parry_window = false
	is_telegraphing = false
	is_parryable = false
	d85_quake_timer = 0.0
	_pin_release_pending = false
	state = BossState.IDLE_HOVER
	_state_timer = 0.85
	phase_changed.emit(3)
	hp_changed.emit(hp, max_hp, phase)
	boss_feedback.emit("P3（50 HP）：切 [3] 外环 2.0g 压扁巨像（24 HP）· 红激光按 [B+LB] 弹反（12 HP）！", Color(1.0, 0.78, 0.28))

	# 若玩家在 P2 已处于外环高重力带，进 P3 后立刻衔接压扁高光！
	if env_gravity_g >= 0.85 and flatten_cooldown <= 0.0:
		trigger_gravity_flatten()


func _enter_victory_cradle() -> void:
	is_defeated = true
	permanently_defeated = true
	victory_cradle_active = true
	hp = 0
	state = BossState.DEFEATED
	red_laser_active = false
	red_laser_parry_window = false
	is_telegraphing = false
	is_parryable = false
	shroud_active = false
	laser_sweep_state_changed.emit(false, false)
	for pin in _chest_pins:
		pin.visible = false
		pin.is_defeated = true
	if audio_chime != null:
		audio_chime.play_chime(3.2)
	camera_shake_requested.emit(0.22, 0.40)
	hp_changed.emit(0, max_hp, phase)
	defeated_signal.emit()


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hurt_cooldown = maxf(0.0, _hurt_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	flatten_cooldown = maxf(0.0, flatten_cooldown - delta)

	# 胸栓物理与高亮更新（即使在跪地/剧震中也保持丝滑）
	for pin in _chest_pins:
		if not pin.is_defeated and pin.visible:
			if not pin.on_floor and not pin.is_falling_to_floor:
				pin.global_position = global_position + pin.chest_offset
			pin.tick_visual(delta)

	# 处理连发吞弹队列（P2/P3 隔拍 0.42s 发 2 颗慢球）
	if not is_defeated and _orb_burst_left > 0:
		_orb_burst_timer -= delta
		if _orb_burst_timer <= 0.0:
			_fire_molten_orb()
			_orb_burst_left -= 1
			_orb_burst_timer = 0.46

	_flatten_drop_offset_y = maxf(0.0, _flatten_drop_offset_y - delta * 26.0)
	if _slam_ring_progress < 1.0:
		_slam_ring_progress = minf(1.0, _slam_ring_progress + delta * 1.9)

	if is_defeated:
		_tick_gentle_cradle(delta)
		_update_visual_states(delta)
		return

	# D-85 0.8s 剧震计时（倒计时结束震落全部未拆胸栓）
	if d85_quake_timer > 0.0:
		d85_quake_timer = maxf(0.0, d85_quake_timer - delta)
		if d85_quake_timer <= 0.0 and _pin_release_pending:
			_drop_unbroken_pins_to_floor()
			state = BossState.IDLE_HOVER
			_state_timer = 1.2

	# 目标悬浮高度随重力带平滑过渡
	var target_y: float = HOVER_Y_ZERO_G
	if state == BossState.KNEEL_VULNERABLE or state == BossState.GRAVITY_SLAM_FALL or state == BossState.GRAVITY_CRUSH_WINDUP:
		target_y = GROUND_Y
	elif env_gravity_g >= 0.85:
		target_y = HOVER_Y_HIGH_G
	global_position.y = lerpf(global_position.y, target_y, clampf(delta * 5.2, 0.0, 1.0))
	var sway_amp: float = 2.6 if phase == 2 else 1.4
	global_position.x = lerpf(global_position.x, _home_pos.x + sin(_anim_time * 0.68) * sway_amp, clampf(delta * 1.4, 0.0, 1.0))
	global_position.z = 0.0

	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
	# 胸舱敞开期保持安全碰撞免伤，方便 eevo 跳进或滚球拆栓
	if chest_open and phase == 2:
		stun_timer = maxf(stun_timer, 0.25)

	match state:
		BossState.INTRO_SHOWCASE:
			_state_timer -= delta
			is_telegraphing = false
			is_parryable = false
			if _state_timer <= 0.0:
				state = BossState.IDLE_HOVER
				_state_timer = 0.75
		BossState.IDLE_HOVER:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_choose_next_attack()
		BossState.SOLAR_SWEEP_WINDUP:
			_state_timer -= delta
			is_telegraphing = true
			var t_prog: float = 1.0 - clampf(_state_timer / SOLAR_WINDUP_DUR, 0.0, 1.0)
			solar_beam_angle = _solar_sweep_start_angle
			if _state_timer <= 0.0:
				state = BossState.SOLAR_SWEEP_ACTIVE
				_state_timer = SOLAR_ACTIVE_DUR
				_solar_hit_player_this_sweep = false
				solar_sweeps_done += 1
			elif t_prog < 0.35:
				_solar_sweep_start_angle = _aim_angle_to_player() - 0.24
				_solar_sweep_end_angle = _aim_angle_to_player() + 0.24
		BossState.SOLAR_SWEEP_ACTIVE:
			_state_timer -= delta
			var s_prog: float = 1.0 - clampf(_state_timer / SOLAR_ACTIVE_DUR, 0.0, 1.0)
			solar_beam_angle = lerp_angle(_solar_sweep_start_angle, _solar_sweep_end_angle, s_prog)
			_check_solar_beam_hit()
			if _state_timer <= 0.0:
				is_telegraphing = false
				state = BossState.IDLE_HOVER
				_state_timer = 1.25
		BossState.MOLTEN_ORB_WINDUP:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_fire_molten_orb()
				if phase >= 2 or not shroud_active:
					_orb_burst_left = 1
					_orb_burst_timer = 0.52
				state = BossState.IDLE_HOVER
				_state_timer = 1.35 if phase == 2 else 1.15
		BossState.RED_LASER_WINDUP:
			_state_timer -= delta
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			red_laser_active = true
			# D-83 缓慢追锁玩家（慢走难甩脱，RB/RT 高速机动可摆脱！）
			red_laser_angle = _move_angle_toward(red_laser_angle, _aim_angle_to_player(), 1.05 * delta)
			red_laser_parry_window = _state_timer <= LASER_PARRY_GRACE
			laser_sweep_state_changed.emit(true, red_laser_parry_window)
			if _state_timer <= 0.0:
				state = BossState.RED_LASER_SWEEP
				_state_timer = RED_LASER_ACTIVE_DUR
				_laser_deflected_this_sweep = false
				_laser_hit_player_this_sweep = false
				red_laser_parry_window = true
				red_laser_sweeps_done += 1
		BossState.RED_LASER_SWEEP:
			_state_timer -= delta
			red_laser_angle = _move_angle_toward(red_laser_angle, _aim_angle_to_player(), 0.56 * delta)
			_check_red_laser_hit()
			if _state_timer <= 0.0:
				red_laser_active = false
				red_laser_parry_window = false
				is_telegraphing = false
				is_parryable = false
				attack_weight = &"light"
				laser_sweep_state_changed.emit(false, false)
				state = BossState.IDLE_HOVER
				_state_timer = 1.25
		BossState.GRAVITY_CRUSH_WINDUP:
			_state_timer -= delta
			is_telegraphing = true
			if _state_timer <= 0.0:
				is_telegraphing = false
				ground_waves_fired += 1
				_slam_ring_progress = 0.0
				camera_shake_requested.emit(0.42, 0.28)
				if audio_chime != null:
					audio_chime.play_heavy_clash_boom()
				spawn_ground_waves_requested.emit(global_position.x)
				state = BossState.IDLE_HOVER
				_state_timer = 1.35
		BossState.KNEEL_VULNERABLE:
			kneel_timer = maxf(0.0, kneel_timer - delta)
			stun_timer = maxf(stun_timer, 0.25)
			if kneel_timer <= 0.0:
				state = BossState.IDLE_HOVER
				_state_timer = 0.9
				boss_feedback.emit("巨像重新撑起！切离再回 [3] 压扁（24 HP）或弹反红激光（12 HP）！", Color(1.0, 0.80, 0.36))
		BossState.D85_QUAKE:
			# 等待 d85_quake_timer 结束震落胸栓
			pass
		_:
			pass

	_update_visual_states(delta)


func _choose_next_attack() -> void:
	if phase == 1:
		if _next_move_idx % 2 == 0:
			state = BossState.MOLTEN_ORB_WINDUP
			_state_timer = ORB_WINDUP_DUR
		else:
			var aim_a: float = _aim_angle_to_player()
			_solar_sweep_start_angle = aim_a - 0.26
			_solar_sweep_end_angle = aim_a + 0.26
			solar_beam_angle = _solar_sweep_start_angle
			state = BossState.SOLAR_SWEEP_WINDUP
			_state_timer = SOLAR_WINDUP_DUR
		_next_move_idx += 1
	elif phase == 2:
		state = BossState.MOLTEN_ORB_WINDUP
		_state_timer = ORB_WINDUP_DUR + 0.14
		_next_move_idx += 1
	else:
		var slot_mod: int = _next_move_idx % 3
		if slot_mod == 0:
			red_laser_angle = _aim_angle_to_player()
			state = BossState.RED_LASER_WINDUP
			_state_timer = RED_LASER_WINDUP_DUR
			_laser_deflected_this_sweep = false
		elif slot_mod == 1 and env_gravity_g >= 0.85:
			state = BossState.GRAVITY_CRUSH_WINDUP
			_state_timer = GRAVITY_CRUSH_WINDUP_DUR
		else:
			state = BossState.MOLTEN_ORB_WINDUP
			_state_timer = ORB_WINDUP_DUR
		_next_move_idx += 1


func _aim_angle_to_player() -> float:
	var origin := global_position + Vector3(0.0, 2.45, 0.0)
	if _player_ref == null or not is_instance_valid(_player_ref):
		return PI
	var dx: float = _player_ref.global_position.x - origin.x
	var dy: float = _player_ref.global_position.y - origin.y
	if absf(dx) < 0.15 and absf(dy) < 0.15:
		return PI
	return atan2(dy, dx)


func _move_angle_toward(from_a: float, to_a: float, max_step: float) -> float:
	var diff: float = wrapf(to_a - from_a, -PI, PI)
	if absf(diff) <= max_step:
		return to_a
	return from_a + signf(diff) * max_step


func _point_to_ray_dist(point_xy: Vector2, origin_xy: Vector2, dir_xy: Vector2, max_len: float) -> float:
	var to_p: Vector2 = point_xy - origin_xy
	var proj: float = to_p.dot(dir_xy)
	if proj < 0.0 or proj > max_len:
		return 9999.0
	return (to_p - dir_xy * proj).length()


func _fire_molten_orb() -> void:
	molten_orbs_fired += 1
	var target: Vector3 = Vector3(-4.5, 2.0, 0.0)
	if _player_ref != null and is_instance_valid(_player_ref):
		target = _player_ref.global_position
	var side_x: float = 1.4 if target.x > global_position.x else -1.4
	var origin: Vector3 = global_position + Vector3(side_x, 2.35, 0.0)
	var dir := Vector3(target.x - origin.x, target.y - origin.y, 0.0)
	if dir.length_squared() < 0.04:
		dir = Vector3(side_x, 0.0, 0.0)
	spawn_orb_requested.emit(origin, dir.normalized() * 6.8)


func _check_solar_beam_hit() -> void:
	if _solar_hit_player_this_sweep or _player_ref == null or not is_instance_valid(_player_ref):
		return
	var origin := Vector2(global_position.x, global_position.y + 2.45)
	var dir := Vector2(cos(solar_beam_angle), sin(solar_beam_angle))
	var p := Vector2(_player_ref.global_position.x, _player_ref.global_position.y)
	if _point_to_ray_dist(p, origin, dir, SOLAR_BEAM_LEN) <= 0.72:
		if _player_ref.has_method("take_damage"):
			var push_x: float = signf(dir.x) if absf(dir.x) > 0.1 else -1.0
			_player_ref.call("take_damage", 1, Vector3(push_x, 0.35, 0.0), &"solar_sweep")
		_solar_hit_player_this_sweep = true


func _check_red_laser_hit() -> void:
	if _laser_hit_player_this_sweep or _laser_deflected_this_sweep or _player_ref == null or not is_instance_valid(_player_ref):
		return
	var origin := Vector2(global_position.x, global_position.y + 2.45)
	var dir := Vector2(cos(red_laser_angle), sin(red_laser_angle))
	var p := Vector2(_player_ref.global_position.x, _player_ref.global_position.y)
	if _point_to_ray_dist(p, origin, dir, RED_LASER_BEAM_LEN) > 0.92:
		return
	# 若玩家正在 B+LB 重钟弹反窗 → 立刻反贯红激光 12 HP！
	if _player_ref.has_method("get_active_parry_tier"):
		var pw_var: Variant = _player_ref.get("_parry_window_timer")
		var pw: float = float(pw_var) if pw_var != null else 0.0
		if pw > 0.0 and StringName(_player_ref.call("get_active_parry_tier")) == &"heavy":
			deflect_red_laser()
			if _player_ref.has_method("collect_energy_orb"):
				_player_ref.call("collect_energy_orb", 100.0)
			if _player_ref.has_method("gain_overcharge"):
				_player_ref.call("gain_overcharge", 1)
			return
	if _player_ref.has_method("take_damage"):
		var push_x: float = signf(dir.x) if absf(dir.x) > 0.1 else -1.0
		_player_ref.call("take_damage", 1, Vector3(push_x, 0.45, 0.0), &"red_laser")
	_laser_hit_player_this_sweep = true


func _tick_gentle_cradle(delta: float) -> void:
	global_position.y = lerpf(global_position.y, 4.2 + sin(_anim_time * 1.1) * 0.35, delta * 2.4)
	global_position.x = lerpf(global_position.x, 0.0, delta * 1.8)
	_body_pivot.scale = _body_pivot.scale.lerp(Vector3(1.18, 0.42, 1.18), delta * 1.8)


func _update_visual_states(delta: float) -> void:
	if _halo_outer != null:
		_halo_outer.rotation.z += delta * (0.28 if victory_cradle_active else 0.42)
	if _halo_mid != null:
		_halo_mid.rotation.z -= delta * (0.40 if victory_cradle_active else 0.65)
	if _halo_inner != null:
		_halo_inner.rotation.z += delta * 0.90
	if _helmet_orbit_root != null:
		_helmet_orbit_root.rotation.z += delta * (0.34 if victory_cradle_active else 0.16)

	if _fire_shroud != null:
		_fire_shroud.visible = shroud_active and not is_defeated
		if _fire_shroud.visible:
			_fire_shroud.rotation.z -= delta * 1.8
			var s: float = 1.0 + sin(_anim_time * 11.0) * 0.06
			_fire_shroud.scale = Vector3(s, s, s)

	var door_x: float = 1.38 if (chest_open or victory_cradle_active) else 0.60
	if _chest_door_l != null:
		_chest_door_l.position.x = lerpf(_chest_door_l.position.x, -door_x, clampf(delta * 6.0, 0.0, 1.0))
	if _chest_door_r != null:
		_chest_door_r.position.x = lerpf(_chest_door_r.position.x, door_x, clampf(delta * 6.0, 0.0, 1.0))

	if _solar_beam != null:
		var solar_active: bool = state == BossState.SOLAR_SWEEP_ACTIVE
		var solar_windup: bool = state == BossState.SOLAR_SWEEP_WINDUP
		_solar_beam.visible = solar_active
		if _solar_sight != null:
			_solar_sight.visible = solar_windup
		var s_pivot := Vector3(0.0, 2.45, 0.85)
		var s_dir := Vector3(cos(solar_beam_angle), sin(solar_beam_angle), 0.0)
		if solar_active:
			_solar_beam.rotation = Vector3(0.0, 0.0, solar_beam_angle)
			_solar_beam.position = s_pivot + s_dir * (SOLAR_BEAM_LEN * 0.5)
			_solar_mat.albedo_color = Color(1.0, 0.72, 0.16, 0.84)
		if solar_windup and _solar_sight != null:
			_solar_sight.rotation = Vector3(0.0, 0.0, solar_beam_angle)
			_solar_sight.position = s_pivot + s_dir * (SOLAR_BEAM_LEN * 0.5)
			_solar_sight_mat.albedo_color = Color(1.0, 0.90, 0.42, 0.85 if fmod(_anim_time, 0.14) < 0.07 else 0.30)

	if _red_laser_beam != null:
		var l_active: bool = state == BossState.RED_LASER_SWEEP and red_laser_active and not is_defeated
		var l_windup: bool = state == BossState.RED_LASER_WINDUP and red_laser_active and not is_defeated
		var l_pivot := Vector3(0.0, 2.45, 0.95)
		var l_dir := Vector3(cos(red_laser_angle), sin(red_laser_angle), 0.0)
		# 全向统一公式：rotation.z = red_laser_angle 严格对齐 (+cos θ, +sin θ)（修复旧版反角错位！）
		_red_laser_beam.visible = l_active
		if l_active:
			_red_laser_beam.rotation = Vector3(0.0, 0.0, red_laser_angle)
			_red_laser_beam.position = l_pivot + l_dir * (RED_LASER_BEAM_LEN * 0.5)
			if red_laser_parry_window:
				_laser_mat.albedo_color = Color(1.0, 0.92, 0.68, 0.95) if fmod(_anim_time, 0.12) < 0.06 else Color(1.0, 0.12, 0.10, 0.92)
			else:
				_laser_mat.albedo_color = Color(1.0, 0.14, 0.12, 0.78)
		if _red_laser_sight != null:
			_red_laser_sight.visible = l_windup
			if l_windup:
				_red_laser_sight.rotation = Vector3(0.0, 0.0, red_laser_angle)
				_red_laser_sight.position = l_pivot + l_dir * (RED_LASER_BEAM_LEN * 0.5)
				_red_laser_sight_mat.albedo_color = Color(1.0, 0.94, 0.58, 0.95) if (red_laser_parry_window and fmod(_anim_time, 0.10) < 0.05) else Color(1.0, 0.16, 0.12, 0.80)

	# 洁白瓷殿裙摆：战斗轻拢垂立，真结局缓缓张开成黄金摇篮翅膀！
	if _robe_l != null and _robe_r != null:
		var robe_ang: float = 0.95 if victory_cradle_active else (0.36 if state == BossState.KNEEL_VULNERABLE else 0.18)
		_robe_l.rotation.z = lerpf(_robe_l.rotation.z, -robe_ang, clampf(delta * 3.5, 0.0, 1.0))
		_robe_r.rotation.z = lerpf(_robe_r.rotation.z, robe_ang, clampf(delta * 3.5, 0.0, 1.0))

	# 胸口 3 枚图形提醒灯（白=锁稳，橙闪=露栓可拆，暗绿=已拆完）
	for bi in range(_pin_beacons.size()):
		var bmat := _pin_beacon_mats[bi]
		var pin_broken: bool = bi < pins_broken
		if victory_cradle_active:
			bmat.albedo_color = Color(1.0, 0.92, 0.52)
			bmat.emission = Color(1.0, 0.88, 0.44)
			bmat.emission_energy_multiplier = 2.6
		elif pin_broken:
			bmat.albedo_color = Color(0.28, 0.44, 0.42)
			bmat.emission = Color(0.24, 0.72, 0.56)
			bmat.emission_energy_multiplier = 0.35
		elif chest_open:
			var flash_on: bool = fmod(_anim_time * 5.0 + float(bi) * 0.4, 1.0) < 0.55
			bmat.albedo_color = Color(1.0, 0.56, 0.14) if flash_on else Color(1.0, 0.92, 0.48)
			bmat.emission = Color(1.0, 0.48, 0.10)
			bmat.emission_energy_multiplier = 3.2 if flash_on else 1.4
		else:
			bmat.albedo_color = Color(0.92, 0.96, 1.0)
			bmat.emission = Color(0.86, 0.94, 1.0)
			bmat.emission_energy_multiplier = 1.4

	# 压扁 / 登场 / 地震冲击光环扩散
	if _slam_ring != null:
		if _slam_ring_progress < 1.0:
			_slam_ring.visible = true
			var rs: float = lerpf(1.0, 5.2, _slam_ring_progress)
			_slam_ring.scale = Vector3(rs, rs, 1.0)
			_slam_ring_mat.albedo_color = Color(1.0, 0.86, 0.30, (1.0 - _slam_ring_progress) * 0.78)
		else:
			_slam_ring.visible = false

	# 破防 / 跪地金色暖雾（瓷缝喷气细节）
	var show_steam: bool = not is_defeated and (state == BossState.KNEEL_VULNERABLE or stun_timer > 0.4)
	for pi in range(_steam_puffs.size()):
		var puff := _steam_puffs[pi]
		puff.visible = show_steam
		if show_steam:
			var phase_p: float = fmod(_anim_time * 1.4 + float(pi) * 0.17, 1.0)
			var side_p: float = -1.0 if pi % 2 == 0 else 1.0
			puff.position = Vector3(side_p * (1.2 + phase_p * 2.2), 1.4 + phase_p * 2.6, 0.9)
			var ps: float = lerpf(0.45, 1.45, phase_p)
			puff.scale = Vector3(ps, ps, ps)

	if not is_defeated:
		var target_scale := Vector3.ONE
		if state == BossState.KNEEL_VULNERABLE:
			target_scale = Vector3(1.26, 0.54, 1.15)
		elif state == BossState.INTRO_SHOWCASE:
			target_scale = Vector3(1.04, 0.93, 1.04)
		elif state == BossState.GRAVITY_CRUSH_WINDUP:
			target_scale = Vector3(0.92, 1.16, 0.92)
		elif d85_quake_timer > 0.0:
			_body_pivot.position.x = sin(_anim_time * 52.0) * 0.28
		else:
			_body_pivot.position.x = 0.0
		_body_pivot.position.y = _flatten_drop_offset_y
		_body_pivot.scale = _body_pivot.scale.lerp(target_scale, clampf(delta * 8.0, 0.0, 1.0))

	if _porcelain_mat != null:
		if _hurt_flash_timer > 0.0:
			_porcelain_mat.emission_enabled = true
			_porcelain_mat.emission = Color(1.0, 0.96, 0.80)
			_porcelain_mat.emission_energy_multiplier = 1.6
		elif victory_cradle_active:
			_porcelain_mat.emission_enabled = true
			_porcelain_mat.emission = Color(1.0, 0.90, 0.58)
			_porcelain_mat.emission_energy_multiplier = 0.95
		else:
			_porcelain_mat.emission_enabled = false

	if _eye_mat != null:
		if victory_cradle_active:
			_eye_mat.albedo_color = Color(0.46, 0.98, 0.74)
			_eye_mat.emission = Color(0.54, 0.98, 0.72)
			_eye_mat.emission_energy_multiplier = 2.4
		elif phase == 3:
			_eye_mat.albedo_color = Color(1.0, 0.24, 0.18)
			_eye_mat.emission = Color(1.0, 0.18, 0.14)
			_eye_mat.emission_energy_multiplier = 3.2
		else:
			_eye_mat.albedo_color = Color(1.0, 0.68, 0.16)
			_eye_mat.emission = Color(1.0, 0.62, 0.12)
			_eye_mat.emission_energy_multiplier = 3.0

	if _helmet_mat != null:
		if victory_cradle_active:
			_helmet_mat.emission = Color(1.0, 0.88, 0.44)
			_helmet_mat.emission_energy_multiplier = 2.8
		else:
			_helmet_mat.emission = Color(0.42, 0.88, 0.96)
			_helmet_mat.emission_energy_multiplier = 0.68

	if _ark_cradle_ring != null:
		var cradle_s: float = 1.48 if victory_cradle_active else 1.0
		_ark_cradle_ring.scale = _ark_cradle_ring.scale.lerp(Vector3(cradle_s, cradle_s, cradle_s), clampf(delta * 2.5, 0.0, 1.0))

	if _status_label != null:
		if victory_cradle_active:
			_status_label.text = "黄金摇篮归位 · 先代回响"
			_status_label.modulate = Color(1.0, 0.94, 0.60)
		elif state == BossState.KNEEL_VULNERABLE:
			_status_label.text = "金冠跪地 %.1fs！" % kneel_timer
			_status_label.modulate = Color(1.0, 0.90, 0.34)
		elif d85_quake_timer > 0.0:
			_status_label.text = "D-85 剧震震栓 %.1fs!" % d85_quake_timer
			_status_label.modulate = Color(1.0, 0.80, 0.24)
		elif phase == 1 and shroud_active:
			_status_label.text = "烈焰护罩（切破口抽风灭火）"
			_status_label.modulate = Color(1.0, 0.56, 0.22)
		elif phase == 2 and not chest_open:
			_status_label.text = "外壳封闭（切 [T] 冷热震裂）"
			_status_label.modulate = Color(0.48, 0.94, 1.0)
		elif phase == 2:
			_status_label.text = "胸栓 %d / 3" % pins_broken
			_status_label.modulate = Color(1.0, 0.88, 0.34)
		elif red_laser_active:
			_status_label.text = "红激光扫射！[B+LB] 弹反 12"
			_status_label.modulate = Color(1.0, 0.32, 0.24)
		else:
			_status_label.text = "切外环 2.0g 压扁（24 HP）"
			_status_label.modulate = Color(1.0, 0.82, 0.34)


func get_state_display_text() -> String:
	if is_defeated:
		return "黄金摇篮归位"
	match state:
		BossState.INTRO_SHOWCASE:
			return "镇核大巨像醒来"
		BossState.SOLAR_SWEEP_WINDUP, BossState.SOLAR_SWEEP_ACTIVE:
			return "日冕扫射"
		BossState.MOLTEN_ORB_WINDUP:
			return "凝聚熔核弹 (D-60)"
		BossState.RED_LASER_WINDUP, BossState.RED_LASER_SWEEP:
			return "红激光核扫射 (B+LB)"
		BossState.GRAVITY_CRUSH_WINDUP:
			return "蓄势震地波 (跳躲)"
		BossState.D85_QUAKE:
			return "D-85 剧震震栓"
		BossState.KNEEL_VULNERABLE:
			return "金冠跪地 %.1fs" % kneel_timer
		_:
			return "守卫巡航"
