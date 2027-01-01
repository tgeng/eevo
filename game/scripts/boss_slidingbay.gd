class_name BossSlidingBay
extends CharacterBody3D

## W-5 Boss「总调配压铸闸卫」（13 · 拼房坦克 Boss）
## 独立工业履带闸卫（严禁继承 TestEnemy）：
## - 低矮宽体铸青铜双盾履带坦克（高约 2.35m、宽约 3.2m）
## - 血量与双阶段：96 HP = 48 (P1) + 48 (P2)，P1 跨半血硬锁 48 HP 转阶段！
## - 两种装甲态：
##   - 常态（铸青铜双盾）：可被 ①鼓风+③真空「压差飓风」轰墙 14 HP + 2.2s 晕眩，随即切重甲！
##   - 配重重甲态（钢蓝锚甲，100% 免风！）：冷蓝火花提示免疫风力，须滑来 ②/⑤ 高压电容舱电击劈甲 12 HP + 2.4s 脆甲窗！
## - 四招互斥：
##   1) DOOR_RAM：D-83 红激光蓄力冲门（attack_weight=&"heavy"），B+LB 震履带脚下打滑 5.2m 失控栽进风/电舱！
##   2) STEEL_WEDGE_TOSS：抛射可被 X/J 劈碎的门口钢楔
##   3) SLAG_ARC_SHOT：吐慢速可吞焊渣电丸（can_swallow=true，供 D-60 反轰 4-5 HP 或远射滑轨锁！）
##   4) BOSS_SLIDE_HIJACK：自己一盾撞滑轨锁，把电容舱推走或把风口怼脸（双向互抢！）
## - P2（48 HP）：偶发在空滑槽挂 3.0s 红锁（由舞台控制：绝不打断正在进行中的风/电爆发）

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal wedge_toss_requested(target_x: float, row_y: float)
signal hijack_target_selected(room_id: int)
signal hijack_slide_requested(room_id: int)
signal hijack_cancelled
signal skid_wall_slam_occurred(wall_x: float, bonus_dmg: int)
signal skid_entered_dock_zone
signal projectile_spawned(proj: EnemyProjectile)
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal defeated_signal

enum BossState {
	DORMANT,
	IDLE_PATROL,
	DOOR_RAM_WINDUP,
	DOOR_RAM_RUSH,
	WEDGE_WINDUP,
	SLAG_WINDUP,
	SLAG_FIRE,
	HIJACK_WINDUP,
	SKIDDING,
	STUNNED,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 96
const PHASE_2_THRESHOLD: int = 48
const ARENA_MIN_X: float = -11.6
const ARENA_MAX_X: float = 11.6
const HIT_CENTER_OFFSET_Y: float = 1.2
const HIT_HALF_EXTENTS := Vector2(1.58, 1.18)

const WHIP_DAMAGE_NORMAL: int = 2
const WHIP_DAMAGE_ARMORED: int = 1
const WHIP_DAMAGE_BRITTLE: int = 3
const SWALLOW_DAMAGE_NORMAL: int = 4
const SWALLOW_DAMAGE_ARMORED: int = 3
const SWALLOW_DAMAGE_BRITTLE: int = 5
const HURRICANE_DAMAGE: int = 14
const ARC_SHATTER_DAMAGE: int = 12
const LT_WELD_ARC_DAMAGE: int = 6
const SKID_WALL_SCRAPE_DAMAGE: int = 2
const SKID_WALL_SLAM_BONUS_DAMAGE: int = 4

const PATROL_SPEED_P1: float = 4.4
const PATROL_SPEED_P2: float = 5.6
const IDLE_DUR_P1: float = 0.85
const IDLE_DUR_P2: float = 0.65
const RAM_WINDUP_P1: float = 0.72
const RAM_WINDUP_P2: float = 0.62
const RAM_SPEED_P1: float = 16.5
const RAM_SPEED_P2: float = 19.5
const RAM_SKID_DISTANCE: float = 5.2
const WEDGE_WINDUP_DUR: float = 0.45
const SLAG_WINDUP_DUR: float = 0.46
const SLAG_INTERVAL: float = 0.40
const HIJACK_WINDUP_DUR: float = 0.55

const MOVE_CYCLE_P1: Array[StringName] = [
	&"SLAG_ARC_SHOT",
	&"DOOR_RAM",
	&"STEEL_WEDGE_TOSS",
	&"BOSS_SLIDE_HIJACK",
]
const MOVE_CYCLE_P2: Array[StringName] = [
	&"BOSS_SLIDE_HIJACK",
	&"DOOR_RAM",
	&"SLAG_ARC_SHOT",
	&"STEEL_WEDGE_TOSS",
]

@export var arena_gravity: float = 34.0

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
var attack_weight: StringName = &"heavy"

# 拼房坦克专属状态与统计
var state: BossState = BossState.DORMANT
var heavy_armor: bool = false
var brittle_timer: float = 0.0
var weld_stun_timer: float = 0.0
var last_damage_dealt: int = 0
var wind_immune_blocks: int = 0
var hurricane_hits_taken: int = 0
var arc_shatters_taken: int = 0
var tread_skids_taken: int = 0
var hijacks_triggered: int = 0
var hijacks_interrupted: int = 0
var wall_slams_taken: int = 0
var wedges_tossed: int = 0
var slag_shots_fired: int = 0
var door_rams_done: int = 0
var skid_dir: float = 1.0
var skid_remaining: float = 0.0
var pending_hijack_room_id: int = -1

var _player_ref: Node3D = null
var _hijack_allowed_cb: Callable = Callable()
var _hijack_picker_cb: Callable = Callable()
var _hijack_lock_pos_cb: Callable = Callable()
var _home_pos := Vector3(1.6, 0.0, 0.0)
var _facing: float = -1.0
var _state_timer: float = 0.0
var _next_move_idx: int = 0
var _hurt_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _slag_left: int = 0
var _slag_cd: float = 0.0
var _ram_hit_player: bool = false
var _skid_hit_bay_reported: bool = false
var _skid_spark_cd: float = 0.0
var _steam_puff_cd: float = 0.0
var _anim_time: float = 0.0
var _turret_recoil: float = 0.0

# 几何视觉部件
var _visual_root: Node3D
var _body_pivot: Node3D
var _hull_mat: StandardMaterial3D
var _shield_mat: StandardMaterial3D
var _armor_plate_l: MeshInstance3D
var _armor_plate_r: MeshInstance3D
var _tread_wheels: Array[MeshInstance3D] = []
var _eye_mat: StandardMaterial3D
var _laser_line: MeshInstance3D
var _laser_mat: StandardMaterial3D
var _hijack_beam: MeshInstance3D
var _hijack_beam_mat: StandardMaterial3D
var _warn_halo: MeshInstance3D
var _stun_stars: Node3D
var _brittle_ring: MeshInstance3D
var _brittle_ring_mat: StandardMaterial3D
var _status_label: Label3D
var _sys_font: SystemFont


func _ready() -> void:
	add_to_group(&"enemies")
	axis_lock_linear_z = true
	floor_max_angle = deg_to_rad(50.0)
	_home_pos = Vector3(global_position.x, 0.0, 0.0)
	global_position.z = 0.0
	_init_font()
	_build_collider()
	_build_visuals()
	_apply_armor_visuals()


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
	box.size = Vector3(3.0, 2.24, 1.8)
	col.shape = box
	col.position = Vector3(0.0, 1.12, 0.0)
	add_child(col)
	collision_mask = 1


## 搭建低矮宽体铸青铜双盾履带闸卫（宽 3.2m × 高 2.35m）
func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_visual_root.add_child(_body_pivot)

	# 铸青铜车体（常态）
	_hull_mat = StandardMaterial3D.new()
	_hull_mat.albedo_color = Color(0.56, 0.42, 0.25)
	_hull_mat.metallic = 0.72
	_hull_mat.roughness = 0.36

	# 前后双盾（重甲态切钢蓝锚甲！）
	_shield_mat = StandardMaterial3D.new()
	_shield_mat.albedo_color = Color(0.76, 0.56, 0.28)
	_shield_mat.metallic = 0.80
	_shield_mat.roughness = 0.28

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.14, 0.16, 0.20)
	iron_mat.metallic = 0.76
	iron_mat.roughness = 0.48

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.92, 0.72, 0.28)
	brass_mat.metallic = 0.86
	brass_mat.roughness = 0.24

	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(1.0, 0.64, 0.16)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(1.0, 0.56, 0.10)
	_eye_mat.emission_energy_multiplier = 2.6

	# 低矮厚重双履带底座
	var tread_mesh := BoxMesh.new()
	tread_mesh.size = Vector3(2.96, 0.68, 0.58)
	for tz in [-0.72, 0.72]:
		var tr := MeshInstance3D.new()
		tr.mesh = tread_mesh
		tr.position = Vector3(0.0, 0.36, tz)
		tr.set_surface_override_material(0, iron_mat)
		_body_pivot.add_child(tr)

	_tread_wheels.clear()
	var w_mesh := CylinderMesh.new()
	w_mesh.top_radius = 0.28
	w_mesh.bottom_radius = 0.28
	w_mesh.height = 1.98
	for wx in [-1.15, -0.4, 0.4, 1.15]:
		var w := MeshInstance3D.new()
		w.mesh = w_mesh
		w.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		w.position = Vector3(wx, 0.30, 0.0)
		w.set_surface_override_material(0, brass_mat)
		_body_pivot.add_child(w)
		_tread_wheels.append(w)

	# 宽体铸青铜主车壳
	var hull := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(2.58, 0.96, 1.66)
	hull.mesh = hm
	hull.position = Vector3(0.0, 1.04, 0.0)
	hull.set_surface_override_material(0, _hull_mat)
	_body_pivot.add_child(hull)

	# 顶部压铸圆顶炮塔 + 琥珀单眸
	var dome := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.72
	dm.bottom_radius = 0.98
	dm.height = 0.58
	dome.mesh = dm
	dome.position = Vector3(0.0, 1.78, 0.0)
	dome.set_surface_override_material(0, _hull_mat)
	_body_pivot.add_child(dome)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.36, 0.22, 0.88)
	visor.mesh = vm
	visor.position = Vector3(0.84, 1.78, 0.0)
	visor.set_surface_override_material(0, iron_mat)
	_body_pivot.add_child(visor)

	var eye := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = 0.16
	em.height = 0.32
	eye.mesh = em
	eye.position = Vector3(0.98, 1.78, 0.28)
	eye.set_surface_override_material(0, _eye_mat)
	_body_pivot.add_child(eye)

	# 焊渣抛射炮管（正面偏上）
	var barrel := MeshInstance3D.new()
	var brm := CylinderMesh.new()
	brm.top_radius = 0.16
	brm.bottom_radius = 0.20
	brm.height = 0.96
	barrel.mesh = brm
	barrel.rotation = Vector3(0.0, 0.0, -PI * 0.5)
	barrel.position = Vector3(1.18, 1.56, 0.0)
	barrel.set_surface_override_material(0, iron_mat)
	_body_pivot.add_child(barrel)

	# 前/后铸青铜冲门双盾（重甲态变钢蓝锚甲且外扩！）
	var sh_mesh := BoxMesh.new()
	sh_mesh.size = Vector3(0.34, 1.48, 1.92)
	_armor_plate_l = MeshInstance3D.new()
	_armor_plate_l.name = "TwinShieldRear"
	_armor_plate_l.mesh = sh_mesh
	_armor_plate_l.position = Vector3(-1.46, 0.98, 0.0)
	_armor_plate_l.rotation = Vector3(0.0, 0.0, 0.14)
	_armor_plate_l.set_surface_override_material(0, _shield_mat)
	_body_pivot.add_child(_armor_plate_l)

	_armor_plate_r = MeshInstance3D.new()
	_armor_plate_r.name = "TwinShieldFront"
	_armor_plate_r.mesh = sh_mesh
	_armor_plate_r.position = Vector3(1.46, 0.98, 0.0)
	_armor_plate_r.rotation = Vector3(0.0, 0.0, -0.14)
	_armor_plate_r.set_surface_override_material(0, _shield_mat)
	_body_pivot.add_child(_armor_plate_r)

	# 顶部锚钩装饰（重甲态亮起钢蓝）
	for sx in [-0.72, 0.72]:
		var lug := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.28, 0.34, 0.28)
		lug.mesh = lm
		lug.position = Vector3(sx, 2.20, 0.0)
		lug.set_surface_override_material(0, _shield_mat)
		_body_pivot.add_child(lug)

	# D-83 红激光冲门预瞄束
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.albedo_color = Color(1.0, 0.14, 0.12, 0.90)
	_laser_line = MeshInstance3D.new()
	var laser_m := BoxMesh.new()
	laser_m.size = Vector3(1.0, 0.12, 0.10)
	_laser_line.mesh = laser_m
	_laser_line.position = Vector3(0.0, 1.0, 0.85)
	_laser_line.set_surface_override_material(0, _laser_mat)
	_laser_line.visible = false
	_visual_root.add_child(_laser_line)

	# 劫持滑轨锁瞄准琥珀光束（指向实际目标滑轨锁，方便玩家提前看懂并打断！）
	_hijack_beam_mat = StandardMaterial3D.new()
	_hijack_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hijack_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hijack_beam_mat.albedo_color = Color(1.0, 0.68, 0.14, 0.88)
	_hijack_beam = MeshInstance3D.new()
	var hbm := BoxMesh.new()
	hbm.size = Vector3(1.0, 0.14, 0.12)
	_hijack_beam.mesh = hbm
	_hijack_beam.top_level = true
	_hijack_beam.set_surface_override_material(0, _hijack_beam_mat)
	_hijack_beam.visible = false
	_visual_root.add_child(_hijack_beam)

	# 撞锁前摇琥珀警示光环
	_warn_halo = MeshInstance3D.new()
	var wm := TorusMesh.new()
	wm.inner_radius = 1.65
	wm.outer_radius = 1.92
	wm.rings = 36
	wm.ring_segments = 10
	_warn_halo.mesh = wm
	_warn_halo.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_warn_halo.position = Vector3(0.0, 1.25, 0.25)
	var wmat := StandardMaterial3D.new()
	wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.albedo_color = Color(1.0, 0.68, 0.14, 0.88)
	_warn_halo.set_surface_override_material(0, wmat)
	_warn_halo.visible = false
	_visual_root.add_child(_warn_halo)

	# 脆甲/电焊破绽青金光环
	_brittle_ring_mat = StandardMaterial3D.new()
	_brittle_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_brittle_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_brittle_ring_mat.albedo_color = Color(0.42, 0.96, 1.0, 0.90)
	_brittle_ring = MeshInstance3D.new()
	var bm := TorusMesh.new()
	bm.inner_radius = 1.85
	bm.outer_radius = 2.08
	bm.rings = 40
	bm.ring_segments = 10
	_brittle_ring.mesh = bm
	_brittle_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_brittle_ring.position = Vector3(0.0, 1.25, 0.0)
	_brittle_ring.set_surface_override_material(0, _brittle_ring_mat)
	_brittle_ring.visible = false
	_visual_root.add_child(_brittle_ring)

	# 眩晕金星
	_stun_stars = Node3D.new()
	_stun_stars.position = Vector3(0.0, 2.75, 0.0)
	_stun_stars.visible = false
	_body_pivot.add_child(_stun_stars)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.92, 0.30)
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.24, 0.24, 0.24)
	for i in range(4):
		var st := MeshInstance3D.new()
		st.mesh = sbox
		st.set_surface_override_material(0, smat)
		var ang: float = TAU * float(i) / 4.0
		st.position = Vector3(cos(ang) * 1.02, 0.0, sin(ang) * 1.02)
		_stun_stars.add_child(st)

	_status_label = Label3D.new()
	_status_label.position = Vector3(0.0, 3.15, 0.4)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.font = _sys_font
	_status_label.font_size = 32
	_status_label.pixel_size = 0.011
	_status_label.outline_size = 7
	_status_label.outline_modulate = Color(0.04, 0.06, 0.09, 0.95)
	_status_label.visible = false
	_status_label.add_to_group(&"cjk_label3d")
	add_child(_status_label)


func set_player_ref(p: Node3D) -> void:
	_player_ref = p


func set_hijack_allowed_checker(cb: Callable) -> void:
	_hijack_allowed_cb = cb


func set_hijack_target_callbacks(picker_cb: Callable, lock_pos_cb: Callable) -> void:
	_hijack_picker_cb = picker_cb
	_hijack_lock_pos_cb = lock_pos_cb


func set_gravity_ratio(g_ratio: float) -> void:
	arena_gravity = maxf(0.0, 34.0 * g_ratio)


## 允许 X/J 下劈与跳踩在活着的低矮坦克顶上安全弹跳（pogo）
func allows_safe_bounce() -> bool:
	return not is_defeated


func wake_up() -> void:
	if state == BossState.DORMANT and not is_defeated:
		_enter_state(BossState.IDLE_PATROL, IDLE_DUR_P1)


## 鸭子类型接口：供 eevo_player.gd 查询
func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)


func get_hit_half_extents() -> Vector2:
	return HIT_HALF_EXTENTS


func get_attack_weight() -> StringName:
	return attack_weight


func is_vulnerable() -> bool:
	return brittle_timer > 0.0 or stun_timer > 0.0 or weld_stun_timer > 0.0


func get_grid_col() -> int:
	return clampi(int(floor((global_position.x + 13.5) / 9.0)), 0, 2)


func get_grid_row() -> int:
	return 1 if global_position.y >= 6.5 else 0


func get_state_display_text() -> String:
	if is_defeated:
		return "绿眸安息"
	if weld_stun_timer > 0.0:
		return "LT 电焊僵直 %.1fs" % weld_stun_timer
	if heavy_armor:
		return "钢蓝重甲（免风！快滑电舱劈甲 -12）"
	if brittle_timer > 0.0:
		return "脆甲破绽 %.1fs（砍 3 / 可再吹风！）" % brittle_timer
	match state:
		BossState.DOOR_RAM_WINDUP:
			return "红激光冲门！（[B+LB] 震履带打滑）"
		BossState.DOOR_RAM_RUSH:
			return "履带双盾冲门中！"
		BossState.SKIDDING:
			return "履带打滑失控中！"
		BossState.WEDGE_WINDUP:
			return "抛射封门钢楔！（[X] 劈碎回蓝）"
		BossState.SLAG_WINDUP, BossState.SLAG_FIRE:
			return "焊渣电丸！（[LB] 吞弹射锁/轰盾）"
		BossState.HIJACK_WINDUP:
			return "劫持滑轨中！（[X/LB] 可打断！）"
		BossState.STUNNED:
			return "眩晕破绽 %.1fs" % stun_timer
		BossState.PHASE_TRANSITION:
			return "P2 超载启动！"
		_:
			return "巡逻戒备"


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hurt_cooldown = maxf(0.0, _hurt_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	brittle_timer = maxf(0.0, brittle_timer - delta)
	weld_stun_timer = maxf(0.0, weld_stun_timer - delta)

	if is_defeated:
		velocity = Vector3.ZERO
		_update_visuals(delta)
		return

	if state == BossState.DORMANT:
		velocity = Vector3.ZERO
		_update_visuals(delta)
		return

	_state_timer = maxf(0.0, _state_timer - delta)
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)

	match state:
		BossState.IDLE_PATROL:
			_tick_idle_patrol(delta)
		BossState.DOOR_RAM_WINDUP:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			velocity.x = move_toward(velocity.x, 0.0, 42.0 * delta)
			if _state_timer <= 0.0:
				_ram_hit_player = false
				door_rams_done += 1
				var spd: float = RAM_SPEED_P1 if phase == 1 else RAM_SPEED_P2
				velocity.x = _facing * spd
				_enter_state(BossState.DOOR_RAM_RUSH, 0.88)
				if audio_chime != null:
					audio_chime.play_beetle_steam_chug()
		BossState.DOOR_RAM_RUSH:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			var target_spd: float = RAM_SPEED_P1 if phase == 1 else RAM_SPEED_P2
			velocity.x = _facing * target_spd
			_check_ram_hit_player()
			var at_wall: bool = (
				is_on_wall()
				or (_facing < 0.0 and global_position.x <= ARENA_MIN_X + 0.18)
				or (_facing > 0.0 and global_position.x >= ARENA_MAX_X - 0.18)
			)
			if at_wall or _state_timer <= 0.0:
				velocity.x = 0.0
				if at_wall:
					camera_shake_requested.emit(0.24, 0.14)
					if audio_chime != null:
						audio_chime.play_iron_clang()
				_enter_state(BossState.IDLE_PATROL, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)
		BossState.SKIDDING:
			is_telegraphing = false
			is_parryable = false
			var skid_spd: float = 13.8
			var step_dx: float = skid_spd * delta
			velocity.x = skid_dir * skid_spd
			skid_remaining = maxf(0.0, skid_remaining - step_dx)
			_skid_spark_cd -= delta
			if _skid_spark_cd <= 0.0:
				_skid_spark_cd = 0.06
				_spawn_tread_spark(Color(1.0, 0.72, 0.22))
			if not _skid_hit_bay_reported:
				_skid_hit_bay_reported = true
				skid_entered_dock_zone.emit()
			var hit_edge: bool = (
				is_on_wall()
				or (skid_dir < 0.0 and global_position.x <= ARENA_MIN_X + 0.18)
				or (skid_dir > 0.0 and global_position.x >= ARENA_MAX_X - 0.18)
			)
			if hit_edge:
				wall_slams_taken += 1
				var bonus: int = _apply_damage_with_phase_gate(SKID_WALL_SLAM_BONUS_DAMAGE)
				_hurt_flash_timer = 0.22
				camera_shake_requested.emit(0.36, 0.22)
				hitstop_requested.emit(0.055)
				if audio_chime != null:
					audio_chime.play_heavy_clash_boom()
				_spawn_popup("撞墙 -%d! 重硬直!" % bonus, Color(1.0, 0.84, 0.26))
				boss_feedback.emit("打滑狠狠撞墙！额外 -%d HP + 2.0s 硬直！" % bonus, Color(1.0, 0.86, 0.30))
				skid_wall_slam_occurred.emit(global_position.x, bonus)
				skid_remaining = 0.0
				if hp <= 0:
					_trigger_defeat()
					return
				if phase == 1 and hp <= PHASE_2_THRESHOLD:
					_enter_phase_2()
					return
				stun_timer = maxf(stun_timer, 2.0)
				_enter_state(BossState.STUNNED, 2.0)
				return
			if skid_remaining <= 0.0:
				velocity.x = 0.0
				var remain_stun: float = maxf(0.95, stun_timer)
				stun_timer = remain_stun
				_enter_state(BossState.STUNNED, remain_stun)
		BossState.WEDGE_WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 34.0 * delta)
			if _state_timer <= 0.0:
				_toss_steel_wedge()
				_enter_state(BossState.IDLE_PATROL, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)
		BossState.SLAG_WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 34.0 * delta)
			if _state_timer <= 0.0:
				_slag_left = 1 if phase == 1 else 2
				_slag_cd = 0.0
				_enter_state(BossState.SLAG_FIRE, 1.0)
		BossState.SLAG_FIRE:
			velocity.x = move_toward(velocity.x, 0.0, 34.0 * delta)
			_slag_cd -= delta
			if _slag_left > 0 and _slag_cd <= 0.0:
				_fire_slag_ball()
				_slag_left -= 1
				_slag_cd = SLAG_INTERVAL
			if _slag_left <= 0 and _slag_cd <= 0.15:
				_enter_state(BossState.IDLE_PATROL, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)
		BossState.HIJACK_WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 36.0 * delta)
			if _hijack_allowed_cb.is_valid() and not bool(_hijack_allowed_cb.call()):
				pending_hijack_room_id = -1
				_enter_state(BossState.IDLE_PATROL, 0.5)
			elif _state_timer <= 0.0:
				hijacks_triggered += 1
				var target_rid: int = pending_hijack_room_id
				pending_hijack_room_id = -1
				hijack_slide_requested.emit(target_rid)
				_enter_state(BossState.IDLE_PATROL, 0.95 if phase == 1 else 0.72)
		BossState.STUNNED:
			is_telegraphing = false
			is_parryable = false
			velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
			if stun_timer <= 0.0 and weld_stun_timer <= 0.0 and _state_timer <= 0.0:
				_enter_state(BossState.IDLE_PATROL, 0.65 if phase == 1 else 0.50)
		BossState.PHASE_TRANSITION:
			velocity.x = move_toward(velocity.x, 0.0, 32.0 * delta)
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_PATROL, 0.65)

	if not is_on_floor():
		velocity.y = maxf(velocity.y - arena_gravity * delta, -26.0)
	elif velocity.y < 0.0:
		velocity.y = 0.0

	velocity.z = 0.0
	move_and_slide()
	global_position.x = clampf(global_position.x, ARENA_MIN_X, ARENA_MAX_X)
	if global_position.y < 0.0:
		global_position.y = 0.0
	global_position.z = 0.0
	_update_visuals(delta)


func _tick_idle_patrol(delta: float) -> void:
	is_telegraphing = false
	is_parryable = false
	var spd: float = PATROL_SPEED_P1 if phase == 1 else PATROL_SPEED_P2
	if _player_ref != null and is_instance_valid(_player_ref):
		var dx: float = _player_ref.global_position.x - global_position.x
		_facing = 1.0 if dx >= 0.0 else -1.0
		if absf(dx) > 6.2:
			velocity.x = move_toward(velocity.x, _facing * spd, 22.0 * delta)
		elif absf(dx) < 3.4:
			velocity.x = move_toward(velocity.x, -_facing * spd * 0.72, 22.0 * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
	if _state_timer <= 0.0:
		_trigger_next_move()


func _trigger_next_move() -> void:
	var cycle: Array[StringName] = MOVE_CYCLE_P1 if phase == 1 else MOVE_CYCLE_P2
	var move_name: StringName = cycle[_next_move_idx % cycle.size()]
	_next_move_idx += 1
	_face_player()

	# 若舞台正忙于滑动/爆发，劫持自动切换成焊渣球
	if move_name == &"BOSS_SLIDE_HIJACK":
		if _hijack_allowed_cb.is_valid() and not bool(_hijack_allowed_cb.call()):
			move_name = &"SLAG_ARC_SHOT"

	match move_name:
		&"DOOR_RAM":
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			_enter_state(BossState.DOOR_RAM_WINDUP, RAM_WINDUP_P1 if phase == 1 else RAM_WINDUP_P2)
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
			boss_feedback.emit("红激光冲门！快用 [B+LB] 震履带让它打滑进风/电舱！", Color(1.0, 0.36, 0.24))
		&"STEEL_WEDGE_TOSS":
			_enter_state(BossState.WEDGE_WINDUP, WEDGE_WINDUP_DUR)
			_spawn_popup("抛钢楔!", Color(0.95, 0.74, 0.34))
		&"SLAG_ARC_SHOT":
			_enter_state(BossState.SLAG_WINDUP, SLAG_WINDUP_DUR)
			_spawn_popup("焊渣电丸!", Color(1.0, 0.56, 0.16))
		&"BOSS_SLIDE_HIJACK":
			pending_hijack_room_id = -1
			if _hijack_picker_cb.is_valid():
				pending_hijack_room_id = int(_hijack_picker_cb.call())
			_enter_state(BossState.HIJACK_WINDUP, HIJACK_WINDUP_DUR)
			_spawn_popup("劫持滑轨! [X/LB打断]", Color(1.0, 0.62, 0.18))
			if audio_chime != null:
				audio_chime.play_iron_clang()
			hijack_target_selected.emit(pending_hijack_room_id)
			boss_feedback.emit("警告！闸卫正在瞄锁抢房！快用 [X] 抽击或 [LB] 弹反打断！", Color(1.0, 0.64, 0.18))


func _toss_steel_wedge() -> void:
	wedges_tossed += 1
	var target_x: float = global_position.x + _facing * 4.2
	if _player_ref != null and is_instance_valid(_player_ref):
		target_x = lerpf(global_position.x, _player_ref.global_position.x, 0.62)
		# 防直接糊脸刷在玩家脚下，留出至少 1.8m 反应距离
		if absf(target_x - _player_ref.global_position.x) < 1.8:
			var side: float = -1.0 if global_position.x < _player_ref.global_position.x else 1.0
			target_x = _player_ref.global_position.x + side * 1.9
	target_x = clampf(target_x, -10.8, 10.8)
	wedge_toss_requested.emit(target_x, 0.0)
	if audio_chime != null:
		audio_chime.play_flipper_snap()


func _fire_slag_ball() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := EnemyProjectile.new()
	proj.name = "SlagArcBall"
	proj.can_swallow = true
	proj.owner_enemy = self

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.36
	col.shape = sph
	proj.add_child(col)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var mesh := SphereMesh.new()
	mesh.radius = 0.36
	mesh.height = 0.72
	orb.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.50, 0.14)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.38, 0.08)
	mat.emission_energy_multiplier = 2.6
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	proj.global_position = Vector3(global_position.x + _facing * 1.55, global_position.y + 1.25, 0.0)
	var dir_x: float = _facing
	if _player_ref != null and is_instance_valid(_player_ref):
		dir_x = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
	var spd: float = 7.8 if phase == 1 else 9.4
	proj.velocity = Vector3(dir_x * spd, 0.0, 0.0)
	slag_shots_fired += 1
	if audio_chime != null:
		audio_chime.play_flipper_snap()
	projectile_spawned.emit(proj)


func _check_ram_hit_player() -> void:
	if _ram_hit_player or _player_ref == null or not is_instance_valid(_player_ref):
		return
	var dx: float = absf(_player_ref.global_position.x - global_position.x)
	var dy: float = absf(_player_ref.global_position.y - (global_position.y + 1.1))
	if dx <= 1.85 and dy <= 1.45:
		_ram_hit_player = true
		if _player_ref.has_method("take_damage"):
			_player_ref.call("take_damage", 1, Vector3(_facing, 0.45, 0.0), &"door_ram")


## ① 增压鼓风 + ③ 泄压真空「压差飓风」命中结算！
## 常态：14 HP + 2.2s 晕眩，随即切「配重重甲态」（100% 免风！）
## 重甲态：100% 免疫（0 HP + 冷蓝火花！）
func apply_hurricane_blast(wind_dir: float) -> Dictionary:
	if is_defeated:
		return {"hit": false, "damage": 0, "immune": false}
	if heavy_armor:
		wind_immune_blocks += 1
		_spawn_popup("钢蓝重甲免风 0!", Color(0.54, 0.80, 1.0))
		if audio_chime != null:
			audio_chime.play_iron_clang()
		boss_feedback.emit("钢蓝重甲 100% 免风！快滑 [高压电舱] 贴脸电劈破甲 (-12 HP)！", Color(0.54, 0.84, 1.0))
		return {"hit": false, "damage": 0, "immune": true}

	hurricane_hits_taken += 1
	var applied: int = _apply_damage_with_phase_gate(HURRICANE_DAMAGE)
	_hurt_flash_timer = 0.24
	_turret_recoil = 0.26
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	camera_shake_requested.emit(0.36, 0.24)
	hitstop_requested.emit(0.06)

	# 沿风向猛轰贴墙并立即进入配重重甲态！
	var push_dir: float = 1.0 if wind_dir >= 0.0 else -1.0
	global_position.x = clampf(global_position.x + push_dir * 4.4, ARENA_MIN_X, ARENA_MAX_X)
	heavy_armor = true
	brittle_timer = 0.0
	_apply_armor_visuals()
	_spawn_popup("-%d 压差飓风! 切重甲!" % applied, Color(0.42, 0.98, 1.0))
	boss_feedback.emit("压差飓风 -%d HP + 2.2s 晕眩！闸卫切「钢蓝重甲」（免风！快滑电舱！）" % applied, Color(0.46, 0.98, 1.0))

	if hp <= 0:
		_trigger_defeat()
		return {"hit": true, "damage": applied, "immune": false}

	if phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
	else:
		stun_timer = maxf(stun_timer, 2.2)
		_enter_state(BossState.STUNNED, 2.2)
	return {"hit": true, "damage": applied, "immune": false}


## ②/⑤ 高压电容舱「高压电弧」破甲结算！
## 重甲态：劈碎重甲 12 HP + 2.4s 脆甲窗（可再吃飓风！连套 = 26 HP！）
func apply_capacitor_arc(force_weld: bool = false, weld_dur: float = 2.2) -> Dictionary:
	if is_defeated:
		return {"hit": false, "damage": 0, "shattered": false}
	var shattered: bool = heavy_armor
	var dmg: int = ARC_SHATTER_DAMAGE if heavy_armor else (LT_WELD_ARC_DAMAGE if force_weld else 0)
	if dmg <= 0 and not force_weld:
		return {"hit": false, "damage": 0, "shattered": false}

	var applied: int = _apply_damage_with_phase_gate(dmg) if dmg > 0 else 0
	_hurt_flash_timer = 0.24
	if shattered:
		arc_shatters_taken += 1
		heavy_armor = false
		brittle_timer = 2.4
		_apply_armor_visuals()
		_spawn_popup("-%d 高压劈甲! 脆甲2.4s!" % applied, Color(0.86, 0.56, 1.0))
		boss_feedback.emit("高压电弧劈碎重甲！-%d HP + 2.4s 脆甲窗（可再吹飓风凑 26 HP 连套！）" % applied, Color(0.88, 0.58, 1.0))
	elif force_weld:
		_spawn_popup("-%d LT 电焊定身!" % applied, Color(0.46, 0.98, 1.0))
		boss_feedback.emit("LT 强启邻舱满功率电焊！-%d HP + %.1fs 焊停！" % [applied, weld_dur], Color(0.46, 0.98, 1.0))

	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	camera_shake_requested.emit(0.32, 0.22)
	hitstop_requested.emit(0.055)

	if hp <= 0:
		_trigger_defeat()
		return {"hit": true, "damage": applied, "shattered": shattered}

	if phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
	else:
		var st: float = weld_dur if force_weld else 2.4
		if force_weld:
			weld_stun_timer = maxf(weld_stun_timer, weld_dur)
		stun_timer = maxf(stun_timer, st)
		_enter_state(BossState.STUNNED, st)
	return {"hit": true, "damage": applied, "shattered": shattered}


## 强制由 LT 触发的 2.2s 电焊僵直（当 Boss 不在重甲且邻舱为风舱时也保证 2.2s 焊停！）
func apply_lt_weld_stun(dur: float = 2.2) -> void:
	if is_defeated:
		return
	weld_stun_timer = maxf(weld_stun_timer, dur)
	stun_timer = maxf(stun_timer, dur)
	_enter_state(BossState.STUNNED, dur)


## 严格 5 参数兼容 eevo_player.gd 与 EnemyProjectile
func take_damage(amount: int, _hit_dir: Vector3, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated:
		return false
	if not ignore_cooldown and _hurt_cooldown > 0.0:
		return false

	var vuln: bool = is_vulnerable()
	var final_dmg: int = amount
	var was_hijacking: bool = (state == BossState.HIJACK_WINDUP)
	match hit_source:
		&"whip":
			if vuln:
				final_dmg = WHIP_DAMAGE_BRITTLE
			elif heavy_armor:
				final_dmg = WHIP_DAMAGE_ARMORED
			else:
				final_dmg = WHIP_DAMAGE_NORMAL
			if heavy_armor and not vuln:
				_spawn_popup("-%d 重甲减伤! 滑电舱!" % final_dmg, Color(0.56, 0.84, 1.0))
			else:
				_spawn_popup("-%d%s" % [final_dmg, (" 破绽!" if vuln else "")], Color(1.0, 0.92, 0.34) if vuln else Color(1.0, 0.96, 0.86))
		&"swallow_shot":
			if vuln:
				final_dmg = SWALLOW_DAMAGE_BRITTLE
			elif heavy_armor:
				final_dmg = SWALLOW_DAMAGE_ARMORED
			else:
				final_dmg = SWALLOW_DAMAGE_NORMAL
			_spawn_popup("-%d 焊渣反轰%s!" % [final_dmg, ("(重甲)" if heavy_armor and not vuln else "")], Color(0.46, 1.0, 0.92))
		_:
			_spawn_popup("-%d" % final_dmg, Color(1.0, 0.86, 0.36))

	var applied: int = _apply_damage_with_phase_gate(final_dmg)
	_hurt_cooldown = 0.16
	_hurt_flash_timer = 0.14
	if was_hijacking and (hit_source == &"whip" or hit_source == &"swallow_shot" or cause_stun):
		interrupt_hijack()
	if audio_chime != null:
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.10, 0.08)

	if hp <= 0:
		_trigger_defeat()
		return applied > 0

	if phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
		return true

	if cause_stun and hit_source == &"swallow_shot":
		apply_stun(0.85, Vector3.ZERO)
	return true


## 打断 Boss 正在瞄准的劫持撞锁前摇（主动反制！）
func interrupt_hijack() -> bool:
	if state != BossState.HIJACK_WINDUP or is_defeated:
		return false
	hijacks_interrupted += 1
	pending_hijack_room_id = -1
	stun_timer = maxf(stun_timer, 0.85)
	_turret_recoil = 0.28
	_enter_state(BossState.STUNNED, 0.85)
	_spawn_popup("打断劫持! +硬直", Color(1.0, 0.92, 0.30))
	if audio_chime != null:
		audio_chime.play_guard_break_clack()
	boss_feedback.emit("打断劫持抢房！闸卫硬直 0.85s！", Color(1.0, 0.92, 0.30))
	hijack_cancelled.emit()
	return true


## B+LB 震波在履带脚下爆发：借冲门势打滑 5.2m 栽进风/电舱！
func on_heavy_parried(from_pos: Vector3, _aim_dir: Vector3) -> void:
	if is_defeated:
		return
	tread_skids_taken += 1
	pending_hijack_room_id = -1
	skid_dir = 1.0 if global_position.x >= from_pos.x else -1.0
	skid_remaining = RAM_SKID_DISTANCE
	_skid_hit_bay_reported = false
	_skid_spark_cd = 0.0
	var scraped: int = _apply_damage_with_phase_gate(SKID_WALL_SCRAPE_DAMAGE)
	stun_timer = maxf(stun_timer, 1.15)
	_enter_state(BossState.SKIDDING, 0.55)
	_spawn_popup("履带打滑! -%d" % scraped, Color(1.0, 0.82, 0.24))
	boss_feedback.emit("B+LB 钟震履带打滑 %.1fm！撞墙额外 -4 HP 或栽进风/电舱！" % RAM_SKID_DISTANCE, Color(1.0, 0.84, 0.26))
	if hp <= 0:
		_trigger_defeat()
	elif phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()


func on_parried(_from_pos: Vector3, _parry_tier: StringName = &"light") -> void:
	if is_defeated:
		return
	apply_stun(0.95, Vector3.ZERO)
	_spawn_popup("弹反 0.95s!", Color(1.0, 0.92, 0.34))


func apply_stun(duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	stun_timer = maxf(stun_timer, duration)
	is_telegraphing = false
	is_parryable = false
	_enter_state(BossState.STUNNED, duration)


func _apply_damage_with_phase_gate(dmg: int) -> int:
	var prev_hp: int = hp
	var target_hp: int = maxi(0, hp - dmg)
	if phase == 1 and target_hp < PHASE_2_THRESHOLD:
		target_hp = PHASE_2_THRESHOLD
	hp = target_hp
	last_damage_dealt = prev_hp - hp
	hp_changed.emit(hp, max_hp, phase)
	return last_damage_dealt


func _enter_phase_2() -> void:
	phase = 2
	is_telegraphing = false
	is_parryable = false
	_next_move_idx = 0
	_enter_state(BossState.PHASE_TRANSITION, 1.0)
	_spawn_popup("P2 超载! 红锁空槽!", Color(1.0, 0.34, 0.20))
	phase_changed.emit(phase)
	boss_feedback.emit("半血硬锁 48 HP！进入 P2（闸卫偶发 3.0s 红锁空滑槽！）", Color(1.0, 0.44, 0.28))


func _trigger_defeat() -> void:
	is_defeated = true
	permanently_defeated = true
	heavy_armor = false
	brittle_timer = 0.0
	weld_stun_timer = 0.0
	stun_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	velocity = Vector3.ZERO
	skid_remaining = 0.0
	global_position.y = 0.0
	state = BossState.DEFEATED
	_apply_armor_visuals()
	if _eye_mat != null:
		_eye_mat.albedo_color = Color(0.28, 0.94, 0.56)
		_eye_mat.emission = Color(0.24, 0.96, 0.54)
		_eye_mat.emission_energy_multiplier = 2.0
	if _status_label != null:
		_status_label.text = "✓ 压铸闸卫 · 绿眸安息"
		_status_label.modulate = Color(0.46, 0.98, 0.68)
		_status_label.visible = true
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
	defeated_signal.emit()


func force_retry_reset() -> void:
	hp = MAX_HP
	max_hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	heavy_armor = false
	brittle_timer = 0.0
	weld_stun_timer = 0.0
	stun_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"heavy"
	last_damage_dealt = 0
	wind_immune_blocks = 0
	hurricane_hits_taken = 0
	arc_shatters_taken = 0
	tread_skids_taken = 0
	hijacks_triggered = 0
	hijacks_interrupted = 0
	wall_slams_taken = 0
	wedges_tossed = 0
	slag_shots_fired = 0
	door_rams_done = 0
	skid_dir = 1.0
	skid_remaining = 0.0
	pending_hijack_room_id = -1
	_next_move_idx = 0
	_hurt_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_slag_left = 0
	_slag_cd = 0.0
	_ram_hit_player = false
	_skid_hit_bay_reported = false
	_skid_spark_cd = 0.0
	_steam_puff_cd = 0.0
	_turret_recoil = 0.0
	_facing = -1.0
	global_position = _home_pos
	velocity = Vector3.ZERO
	if _eye_mat != null:
		_eye_mat.albedo_color = Color(1.0, 0.64, 0.16)
		_eye_mat.emission = Color(1.0, 0.56, 0.10)
		_eye_mat.emission_energy_multiplier = 2.6
	if _status_label != null:
		_status_label.visible = false
	if _brittle_ring != null:
		_brittle_ring.visible = false
	if _hijack_beam != null:
		_hijack_beam.visible = false
	_apply_armor_visuals()
	_enter_state(BossState.IDLE_PATROL, IDLE_DUR_P1)
	hp_changed.emit(hp, max_hp, phase)


func _enter_state(new_state: BossState, duration: float) -> void:
	state = new_state
	_state_timer = duration
	if new_state != BossState.DOOR_RAM_WINDUP and new_state != BossState.DOOR_RAM_RUSH:
		is_telegraphing = false
		is_parryable = false


func _face_player() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0


func _apply_armor_visuals() -> void:
	if _shield_mat != null:
		if heavy_armor:
			_shield_mat.albedo_color = Color(0.32, 0.56, 0.86)
			_shield_mat.emission_enabled = true
			_shield_mat.emission = Color(0.24, 0.58, 1.0)
			_shield_mat.emission_energy_multiplier = 0.85
		else:
			_shield_mat.albedo_color = Color(0.76, 0.56, 0.28)
			_shield_mat.emission_enabled = false
	if _armor_plate_l != null and _armor_plate_r != null:
		var s: float = 1.18 if heavy_armor else 1.0
		_armor_plate_l.scale = Vector3(s, s, 1.0)
		_armor_plate_r.scale = Vector3(s, s, 1.0)


func _update_visuals(delta: float) -> void:
	if _visual_root != null:
		_visual_root.scale.x = 1.0 if _facing >= 0.0 else -1.0

	if _hull_mat != null:
		if _hurt_flash_timer > 0.0:
			_hull_mat.emission_enabled = true
			_hull_mat.emission = Color(1.0, 0.92, 0.56)
			_hull_mat.emission_energy_multiplier = 2.0
		elif weld_stun_timer > 0.0:
			_hull_mat.emission_enabled = true
			_hull_mat.emission = Color(0.38, 0.96, 1.0)
			_hull_mat.emission_energy_multiplier = 1.4
		elif state == BossState.PHASE_TRANSITION:
			_hull_mat.emission_enabled = true
			_hull_mat.emission = Color(1.0, 0.36, 0.14)
			_hull_mat.emission_energy_multiplier = 1.8
		else:
			_hull_mat.emission_enabled = false

	# 履带滚轮旋转
	var spin: float = velocity.x * delta * 3.6
	for w in _tread_wheels:
		w.rotation.y += spin

	if _body_pivot != null:
		_turret_recoil = maxf(0.0, _turret_recoil - delta * 1.4)
		if is_defeated:
			_body_pivot.position.y = lerpf(_body_pivot.position.y, -0.26, minf(1.0, delta * 6.0))
			_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, -0.06, minf(1.0, delta * 6.0))
			_steam_puff_cd -= delta
			if _steam_puff_cd <= 0.0:
				_steam_puff_cd = 0.65
				_spawn_tread_spark(Color(0.76, 0.94, 0.88), Vector3(0.0, 2.25, 0.2), 1.8)
		elif state == BossState.SKIDDING:
			_body_pivot.position.y = 0.06
			_body_pivot.rotation.z = sin(_anim_time * 32.0) * 0.10
		elif state == BossState.PHASE_TRANSITION:
			_body_pivot.position.y = 0.04 + sin(_anim_time * 36.0) * 0.04
			_body_pivot.rotation.z = sin(_anim_time * 28.0) * 0.07
			_steam_puff_cd -= delta
			if _steam_puff_cd <= 0.0:
				_steam_puff_cd = 0.09
				_spawn_tread_spark(Color(1.0, 0.68, 0.34), Vector3(0.0, 2.35, 0.2), 4.2)
		elif state == BossState.STUNNED:
			_body_pivot.position.y = -0.05
			_body_pivot.rotation.z = sin(_anim_time * 12.0) * 0.06 + _turret_recoil * 0.45
		else:
			_body_pivot.position.y = lerpf(_body_pivot.position.y, absf(sin(_anim_time * 5.0)) * 0.03, minf(1.0, delta * 10.0))
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, _turret_recoil * 0.35, minf(1.0, delta * 10.0))

	if _laser_line != null:
		var show_laser: bool = state == BossState.DOOR_RAM_WINDUP
		_laser_line.visible = show_laser
		if show_laser:
			var beam_len: float = 15.0
			_laser_line.scale = Vector3(beam_len, 1.0 + 0.35 * sin(_anim_time * 38.0), 1.0)
			_laser_line.position = Vector3(beam_len * 0.5 + 1.2, 1.0, 0.90)

	if _hijack_beam != null:
		var show_hijack: bool = (state == BossState.HIJACK_WINDUP and pending_hijack_room_id >= 0 and _hijack_lock_pos_cb.is_valid())
		_hijack_beam.visible = show_hijack
		if show_hijack:
			var origin: Vector3 = global_position + Vector3(0.0, 1.95, 0.85)
			var dst: Vector3 = _hijack_lock_pos_cb.call(pending_hijack_room_id) as Vector3
			dst.z = 0.85
			var diff: Vector3 = dst - origin
			var dlen: float = maxf(0.4, diff.length())
			_hijack_beam.global_position = (origin + dst) * 0.5
			_hijack_beam.scale = Vector3(dlen, 1.0 + 0.45 * sin(_anim_time * 30.0), 1.0)
			_hijack_beam.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))

	if _warn_halo != null:
		_warn_halo.visible = state == BossState.HIJACK_WINDUP
		if _warn_halo.visible:
			var ws: float = 1.0 + 0.12 * sin(_anim_time * 24.0)
			_warn_halo.scale = Vector3(ws, ws, 1.0)

	var vuln: bool = is_vulnerable()
	if _brittle_ring != null:
		_brittle_ring.visible = vuln and not is_defeated
		if _brittle_ring.visible:
			var rs: float = 1.0 + 0.10 * sin(_anim_time * 18.0)
			_brittle_ring.scale = Vector3(rs, rs, 1.0)
			_brittle_ring.rotation.z += delta * 2.8

	if _stun_stars != null:
		_stun_stars.visible = (stun_timer > 0.0 or weld_stun_timer > 0.0) and not is_defeated
		if _stun_stars.visible:
			_stun_stars.rotation.y += delta * 6.0

	if _status_label != null and not is_defeated:
		if weld_stun_timer > 0.0:
			_status_label.text = "电焊僵直! %.1fs" % weld_stun_timer
			_status_label.modulate = Color(0.46, 0.98, 1.0)
			_status_label.visible = true
		elif heavy_armor:
			_status_label.text = "钢蓝重甲 · 免风! [滑电舱破甲]"
			_status_label.modulate = Color(0.56, 0.84, 1.0)
			_status_label.visible = true
		elif state == BossState.DOOR_RAM_WINDUP:
			_status_label.text = "[B+LB 震履带打滑!]"
			_status_label.modulate = Color(1.0, 0.34, 0.24)
			_status_label.visible = true
		elif state == BossState.HIJACK_WINDUP:
			_status_label.text = "劫持滑轨! [X/LB 打断!]"
			_status_label.modulate = Color(1.0, 0.72, 0.18)
			_status_label.visible = true
		elif brittle_timer > 0.0:
			_status_label.text = "脆甲破绽! 砍3 / 再吹风!"
			_status_label.modulate = Color(0.90, 0.60, 1.0)
			_status_label.visible = true
		elif vuln:
			_status_label.text = "硬直! 快追砍!"
			_status_label.modulate = Color(1.0, 0.92, 0.30)
			_status_label.visible = true
		else:
			_status_label.visible = false


func _spawn_tread_spark(color: Color, local_off: Vector3 = Vector3(0.0, 0.25, 0.75), rise_spd: float = 2.6) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var sp := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.22, 0.22, 0.22)
	sp.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	sp.set_surface_override_material(0, mat)
	sp.top_level = true
	parent_node.add_child(sp)
	sp.global_position = global_position + local_off + Vector3(randf_range(-0.9, 0.9), 0.0, 0.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(sp, "global_position", sp.global_position + Vector3(-skid_dir * randf_range(0.6, 1.8), rise_spd * randf_range(0.5, 1.1), 0.0), 0.34)
	tw.tween_property(sp, "scale", Vector3.ONE * 0.12, 0.34)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.34)
	tw.chain().tween_callback(sp.queue_free)


func _spawn_popup(text: String, color: Color) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font = _sys_font
	lbl.font_size = 36
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.modulate = color
	lbl.outline_size = 7
	lbl.outline_modulate = Color(0.04, 0.06, 0.09, 0.95)
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = Vector3(global_position.x, global_position.y + 3.05, 0.85)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.5, 0.78)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.78).set_delay(0.24)
	tw.chain().tween_callback(lbl.queue_free)
