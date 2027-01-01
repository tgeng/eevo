class_name BossClaw
extends CharacterBody3D

## F12 Boss「失控修船机甲」（D-83 / D-84 单只中立摇铃巨爪版）
## 独立工业人设（严禁继承 TestEnemy）：
## - 瓷白装甲 × 深钛金属骨架双足修船机甲（高约 2.9m、宽约 2.2m）
## - 胸腔嵌黄铜警钟（真摇铃扩出金环，P2 假摇铃只喷灰烟闷响不落爪！）
## - 琥珀色单眸（胜利后温和跪地并转为宁静翡翠绿）
## - 双肩前后 4 个亮橙色标准吊环（与带轮废料箱同色，零文字一眼懂“爪子抓这里！”）
## - 右臂重型管钳 / 左臂焊枪喷口
##
## 血量与双阶段：96 HP = 48 (P1) + 48 (P2)，P1 跨半血硬锁 48 HP 转阶段！
## 五招互斥（绝不出现激光抓人 + 推土机冲撞同帧叠加）：
## 1) WRENCH_SWIPE：近身管钳轻扫（无激光，LB 轻弹反 → 1.1s 眩晕）
## 2) WELDER_SHOT：2 发慢速熔渣球（y≈1.15m，can_swallow=true，D-60 反吐 4 HP 或炸废料箱）
## 3) BULLDOZER_CHARGE：红激光蓄力 0.75s（P2 0.65s）→ 高速冲撞；B+LB 借力滑退 4.5m + 1.2s 眩晕（绝不许用 X/J 踹飞！）
## 4) BELL_CALL_CLAW：胸铃摇响呼叫中立巨爪（P2 新增 0.65s 可打断前摇 + FAKE_BELL_RING 假摇铃）
## 5) JUMP_SLAM：跃起砸地制造低矮冲击波，巨响吸引空闲巨爪滑向 Boss 头顶（不自动落爪！）

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal noise_emitted(world_x: float)
signal bell_rung(world_x: float, is_fake: bool)
signal impact_hit_received(source: StringName)
signal projectile_spawned(proj: EnemyProjectile)
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal shockwave_requested(origin: Vector3)
signal defeated_signal

enum BossState {
	DORMANT,
	IDLE_STANCE,
	WRENCH_WINDUP,
	WRENCH_SWING,
	WELDER_WINDUP,
	WELDER_FIRE,
	CHARGE_LASER,
	CHARGE_RUSH,
	BELL_WINDUP,
	FAKE_BELL,
	JUMP_RISE,
	JUMP_SLAM_DROP,
	STUNNED,
	KNEEL_STAGGER,
	DODGE_CLAW,
	CLAW_CARRIED,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 96
const PHASE_2_THRESHOLD: int = 48
const DECK_MIN_X: float = -9.4
const DECK_MAX_X: float = 9.4
const HIT_CENTER_OFFSET_Y: float = 1.45
const HIT_HALF_EXTENTS := Vector2(1.18, 1.48)

const WHIP_DAMAGE: int = 2
const SWALLOW_SHOT_DAMAGE: int = 4
const CRATE_BLAST_DAMAGE: int = 6
const PIT_SLAM_DAMAGE: int = 18
const PIT_SLAM_DAMAGE_OVERLOADED: int = 22

const WALK_SPEED_P1: float = 5.8
const WALK_SPEED_P2: float = 7.4
const IDLE_DUR_P1: float = 0.72
const IDLE_DUR_P2: float = 0.58
const SIDE_HOP_COOLDOWN_P1: float = 1.75
const SIDE_HOP_COOLDOWN_P2: float = 1.25
const SIDE_HOP_SPEED_P1: float = 9.8
const SIDE_HOP_SPEED_P2: float = 12.2
const SIDE_HOP_VY: float = 7.6
const DODGE_DISTANCE_P1: float = 4.6
const DODGE_DISTANCE_P2: float = 5.0
const DODGE_DURATION_P1: float = 0.42
const DODGE_DURATION_P2: float = 0.36
const DODGE_HOP_SPEED: float = 6.2
const DODGE_COOLDOWN: float = 0.55
const SLAG_STUN_DURATION: float = 0.85
const CRATE_STUN_DURATION: float = 0.90
const WRENCH_WINDUP_P1: float = 0.50
const WRENCH_WINDUP_P2: float = 0.42
const WELDER_WINDUP_DUR: float = 0.45
const WELDER_INTERVAL: float = 0.38
const CHARGE_LASER_P1: float = 0.75
const CHARGE_LASER_P2: float = 0.65
const CHARGE_SPEED_P1: float = 17.5
const CHARGE_SPEED_P2: float = 21.0
const CHARGE_SKID_DISTANCE: float = 4.5
const BELL_INTERRUPT_WINDUP_P2: float = 0.65
const JUMP_RISE_SPEED: float = 15.8
const JUMP_DROP_SPEED: float = 27.0
const PIT_STAGGER_P1: float = 1.8
const PIT_STAGGER_P2: float = 1.6

const MOVE_CYCLE_P1: Array[StringName] = [
	&"WELDER_SHOT",
	&"BELL_CALL_CLAW",
	&"JUMP_SLAM",
	&"WRENCH_SWIPE",
	&"BULLDOZER_CHARGE",
]
const MOVE_CYCLE_P2: Array[StringName] = [
	&"FAKE_BELL_RING",
	&"BELL_CALL_CLAW",
	&"JUMP_SLAM",
	&"BULLDOZER_CHARGE",
	&"WELDER_SHOT",
	&"WRENCH_SWIPE",
]

const BASE_ARENA_GRAVITY: float = 34.0

@export var arena_gravity: float = BASE_ARENA_GRAVITY

var audio_chime: AudioChime = null
var gravity_ratio: float = 1.0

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

# 爪子 Boss 专属状态（供舞台控制器与冒烟测试校验）
var state: BossState = BossState.DORMANT
var is_claw_carried: bool = false
var is_kneeling: bool = false
var last_damage_dealt: int = 0
var pit_slams_taken: int = 0
var drag_slashes_taken: int = 0
var real_bells_rung: int = 0
var fake_bells_rung: int = 0
var jump_slams_done: int = 0
var bulldozer_charges_done: int = 0
var wrench_swipes_done: int = 0
var welder_shots_fired: int = 0
var skids_taken: int = 0
var claw_dodges_done: int = 0

var _player_ref: Node3D = null
var _claw_mutex_cb: Callable = Callable()
var _home_pos := Vector3(5.6, 0.0, 0.0)
var _facing: float = -1.0
var _state_timer: float = 0.0
var _next_move_idx: int = 0
var _hurt_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _welder_left: int = 0
var _welder_cd: float = 0.0
var _wrench_hit_done: bool = false
var _skid_remaining: float = 0.0
var _skid_dir: float = 1.0
var _dodge_dir: float = 1.0
var _dodge_cooldown: float = 0.0
var _hop_cooldown: float = 0.9
var _bell_pending_after_windup: bool = false
var _bell_retry_pending: bool = false
var _anim_time: float = 0.0
var _jump_target_x: float = 0.0
var _steam_vent_timer: float = 0.0
var _zero_g_jump_timer: float = 0.0

# 几何视觉部件
var _visual_root: Node3D
var _body_pivot: Node3D
var _torso_mat: StandardMaterial3D
var _titanium_mat: StandardMaterial3D
var _orange_handle_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _bell_mat: StandardMaterial3D
var _chest_bell: MeshInstance3D
var _arm_wrench: Node3D
var _arm_welder: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _laser_line: MeshInstance3D
var _laser_mat: StandardMaterial3D
var _bell_ring_mesh: MeshInstance3D
var _bell_ring_mat: StandardMaterial3D
var _bell_ring_mesh_2: MeshInstance3D
var _bell_ring_mat_2: StandardMaterial3D
var _bell_ring_progress: float = 1.0
var _stun_stars: Node3D
var _vulnerable_ring: MeshInstance3D
var _vulnerable_ring_mat: StandardMaterial3D
var _warn_halo: MeshInstance3D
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
	_apply_phase_visuals()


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
	box.size = Vector3(2.05, 2.85, 1.8)
	col.shape = box
	col.position = Vector3(0.0, 1.43, 0.0)
	add_child(col)
	collision_mask = 1


## 搭建瓷白装甲 × 深钛骨架双足「失控修船机甲」（4 个亮橙色标准吊环 + 胸钟 + 管钳 + 焊枪）
func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_visual_root.add_child(_body_pivot)

	# 瓷白装甲壳（和深青工业修理舱拉开清晰轮廓对比）
	_torso_mat = StandardMaterial3D.new()
	_torso_mat.albedo_color = Color(0.90, 0.92, 0.94)
	_torso_mat.roughness = 0.34
	_torso_mat.metallic = 0.16

	# 深钛机械骨架
	_titanium_mat = StandardMaterial3D.new()
	_titanium_mat.albedo_color = Color(0.18, 0.21, 0.26)
	_titanium_mat.metallic = 0.78
	_titanium_mat.roughness = 0.34

	# 亮橙色标准天车吊环（与地面带轮废料箱把手完全同色，零文字即懂可抓取！）
	_orange_handle_mat = StandardMaterial3D.new()
	_orange_handle_mat.albedo_color = Color(1.0, 0.44, 0.08)
	_orange_handle_mat.roughness = 0.28
	_orange_handle_mat.metallic = 0.22
	_orange_handle_mat.emission_enabled = true
	_orange_handle_mat.emission = Color(1.0, 0.38, 0.06)
	_orange_handle_mat.emission_energy_multiplier = 0.75

	_bell_mat = StandardMaterial3D.new()
	_bell_mat.albedo_color = Color(0.92, 0.72, 0.28)
	_bell_mat.metallic = 0.86
	_bell_mat.roughness = 0.22
	_bell_mat.emission_enabled = true
	_bell_mat.emission = Color(0.96, 0.74, 0.22)
	_bell_mat.emission_energy_multiplier = 0.45

	# 琥珀单眸（通关转翡翠绿）
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(1.0, 0.66, 0.14)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(1.0, 0.60, 0.10)
	_eye_mat.emission_energy_multiplier = 2.6

	# 骨盆与深钛胸芯
	var pelvis := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(1.18, 0.42, 0.96)
	pelvis.mesh = pm
	pelvis.position = Vector3(0.0, 0.98, 0.0)
	pelvis.set_surface_override_material(0, _titanium_mat)
	_body_pivot.add_child(pelvis)

	var core := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.48, 1.24, 1.12)
	core.mesh = cm
	core.position = Vector3(0.0, 1.76, 0.0)
	core.set_surface_override_material(0, _titanium_mat)
	_body_pivot.add_child(core)

	# 瓷白前/后胸甲护壳
	var chest := MeshInstance3D.new()
	var chm := BoxMesh.new()
	chm.size = Vector3(1.72, 1.06, 1.28)
	chest.mesh = chm
	chest.position = Vector3(0.0, 1.88, 0.02)
	chest.set_surface_override_material(0, _torso_mat)
	_body_pivot.add_child(chest)

	# 胸口嵌入式黄铜警钟（摇铃呼叫巨爪的核心视觉锚点！）
	_chest_bell = MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.22
	bm.bottom_radius = 0.38
	bm.height = 0.34
	_chest_bell.mesh = bm
	_chest_bell.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_chest_bell.position = Vector3(0.0, 1.74, 0.72)
	_chest_bell.set_surface_override_material(0, _bell_mat)
	_body_pivot.add_child(_chest_bell)

	# 装甲头罩与凹陷暗钛目镜 + 琥珀单眸
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.96, 0.62, 0.92)
	head.mesh = hm
	head.position = Vector3(0.0, 2.66, 0.04)
	head.set_surface_override_material(0, _torso_mat)
	_body_pivot.add_child(head)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.84, 0.24, 0.16)
	visor.mesh = vm
	visor.position = Vector3(0.0, 2.64, 0.48)
	visor.set_surface_override_material(0, _titanium_mat)
	_body_pivot.add_child(visor)

	var eye := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = 0.14
	em.height = 0.28
	eye.mesh = em
	eye.position = Vector3(0.18, 2.64, 0.56)
	eye.set_surface_override_material(0, _eye_mat)
	_body_pivot.add_child(eye)

	# 双肩厚重装甲块 + 4 个亮橙色标准吊环（左右 × 前后共 4 个！）
	var sh_mesh := BoxMesh.new()
	sh_mesh.size = Vector3(0.56, 0.56, 1.18)
	for side in [-1.0, 1.0]:
		var sh := MeshInstance3D.new()
		sh.mesh = sh_mesh
		sh.position = Vector3(side * 1.06, 2.28, 0.0)
		sh.set_surface_override_material(0, _torso_mat)
		_body_pivot.add_child(sh)

		for z_off in [-0.36, 0.36]:
			var handle := _build_orange_crane_handle()
			handle.name = "OrangeHandle_%s_%s" % [("L" if side < 0.0 else "R"), ("Back" if z_off < 0.0 else "Front")]
			handle.position = Vector3(side * 1.04, 2.62, z_off)
			_body_pivot.add_child(handle)

	# 液压双足
	_leg_l = _build_mech_leg(-0.46)
	_leg_r = _build_mech_leg(0.46)
	_body_pivot.add_child(_leg_l)
	_body_pivot.add_child(_leg_r)

	# 右臂重型管钳 / 左臂焊枪喷口
	_arm_wrench = _build_wrench_arm()
	_arm_welder = _build_welder_arm()
	_body_pivot.add_child(_arm_wrench)
	_body_pivot.add_child(_arm_welder)

	# 推土机冲撞水平红激光瞄准线（D-83 统一重威胁视觉语言！）
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.albedo_color = Color(1.0, 0.14, 0.12, 0.90)
	_laser_line = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(1.0, 0.12, 0.10)
	_laser_line.mesh = lm
	_laser_line.position = Vector3(0.0, 1.35, 0.55)
	_laser_line.set_surface_override_material(0, _laser_mat)
	_laser_line.visible = false
	_visual_root.add_child(_laser_line)

	# 胸铃双层金色扩散波纹环（真摇铃/锁爪才出，大而醒目！）
	_bell_ring_mat = StandardMaterial3D.new()
	_bell_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bell_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bell_ring_mat.albedo_color = Color(1.0, 0.88, 0.24, 0.95)
	_bell_ring_mesh = MeshInstance3D.new()
	var rt := TorusMesh.new()
	rt.inner_radius = 0.84
	rt.outer_radius = 1.04
	rt.rings = 40
	rt.ring_segments = 10
	_bell_ring_mesh.mesh = rt
	_bell_ring_mesh.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_bell_ring_mesh.position = Vector3(0.0, 1.74, 0.88)
	_bell_ring_mesh.set_surface_override_material(0, _bell_ring_mat)
	_bell_ring_mesh.visible = false
	_visual_root.add_child(_bell_ring_mesh)

	_bell_ring_mat_2 = StandardMaterial3D.new()
	_bell_ring_mat_2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bell_ring_mat_2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bell_ring_mat_2.albedo_color = Color(1.0, 0.96, 0.62, 0.85)
	_bell_ring_mesh_2 = MeshInstance3D.new()
	var rt2 := TorusMesh.new()
	rt2.inner_radius = 0.72
	rt2.outer_radius = 0.92
	rt2.rings = 40
	rt2.ring_segments = 10
	_bell_ring_mesh_2.mesh = rt2
	_bell_ring_mesh_2.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_bell_ring_mesh_2.position = Vector3(0.0, 1.74, 0.92)
	_bell_ring_mesh_2.set_surface_override_material(0, _bell_ring_mat_2)
	_bell_ring_mesh_2.visible = false
	_visual_root.add_child(_bell_ring_mesh_2)

	# 眩晕金星环
	_stun_stars = Node3D.new()
	_stun_stars.position = Vector3(0.0, 3.35, 0.0)
	_stun_stars.visible = false
	_body_pivot.add_child(_stun_stars)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.92, 0.30)
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.22, 0.22, 0.22)
	for i in range(4):
		var st := MeshInstance3D.new()
		st.mesh = sbox
		st.set_surface_override_material(0, smat)
		var ang: float = TAU * float(i) / 4.0
		st.position = Vector3(cos(ang) * 0.88, 0.0, sin(ang) * 0.88)
		_stun_stars.add_child(st)

	# 易抓破绽金色光环（硬直/跪地/重招收招时高亮，提示“现在按 Y 抓它！”）
	_vulnerable_ring_mat = StandardMaterial3D.new()
	_vulnerable_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_vulnerable_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_vulnerable_ring_mat.albedo_color = Color(1.0, 0.88, 0.22, 0.90)
	_vulnerable_ring = MeshInstance3D.new()
	var vr := TorusMesh.new()
	vr.inner_radius = 1.46
	vr.outer_radius = 1.66
	vr.rings = 40
	vr.ring_segments = 10
	_vulnerable_ring.mesh = vr
	_vulnerable_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_vulnerable_ring.position = Vector3(0.0, 2.55, 0.0)
	_vulnerable_ring.set_surface_override_material(0, _vulnerable_ring_mat)
	_vulnerable_ring.visible = false
	_body_pivot.add_child(_vulnerable_ring)

	# 轻攻击白金提示圈（区别于红激光！）
	_warn_halo = MeshInstance3D.new()
	var wh := TorusMesh.new()
	wh.inner_radius = 1.38
	wh.outer_radius = 1.54
	_warn_halo.mesh = wh
	_warn_halo.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_warn_halo.position = Vector3(0.0, 1.65, 0.65)
	var wm := StandardMaterial3D.new()
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.albedo_color = Color(1.0, 0.96, 0.72, 0.92)
	_warn_halo.set_surface_override_material(0, wm)
	_warn_halo.visible = false
	_visual_root.add_child(_warn_halo)

	_status_label = Label3D.new()
	_status_label.position = Vector3(0.0, 3.85, 0.45)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.font_size = 34
	_status_label.pixel_size = 0.011
	_status_label.outline_size = 7
	_status_label.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	_status_label.visible = false
	if _sys_font != null:
		_status_label.font = _sys_font
	add_child(_status_label)


func _build_orange_crane_handle() -> Node3D:
	var h := Node3D.new()
	h.add_to_group(&"orange_crane_handles")
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.055
	post_mesh.bottom_radius = 0.055
	post_mesh.height = 0.28
	for sx in [-0.14, 0.14]:
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.position = Vector3(sx, 0.12, 0.0)
		post.set_surface_override_material(0, _orange_handle_mat)
		h.add_child(post)
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.38, 0.10, 0.10)
	bar.mesh = bm
	bar.position = Vector3(0.0, 0.26, 0.0)
	bar.set_surface_override_material(0, _orange_handle_mat)
	h.add_child(bar)
	return h


func _build_mech_leg(ox: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(ox, 0.95, 0.0)
	var thigh := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.38, 0.62, 0.42)
	thigh.mesh = tm
	thigh.position = Vector3(0.0, -0.32, 0.0)
	thigh.set_surface_override_material(0, _titanium_mat)
	pivot.add_child(thigh)

	var shin := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.46, 0.44, 0.56)
	shin.mesh = sm
	shin.position = Vector3(0.0, -0.74, 0.04)
	shin.set_surface_override_material(0, _torso_mat)
	pivot.add_child(shin)
	return pivot


func _build_wrench_arm() -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(1.18, 1.98, 0.18)
	var shaft := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(1.45, 0.24, 0.24)
	shaft.mesh = sm
	shaft.position = Vector3(0.70, -0.18, 0.0)
	shaft.rotation = Vector3(0.0, 0.0, -0.22)
	shaft.set_surface_override_material(0, _titanium_mat)
	pivot.add_child(shaft)

	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.54, 0.62, 0.34)
	head.mesh = hm
	head.position = Vector3(1.42, -0.34, 0.0)
	head.set_surface_override_material(0, _orange_handle_mat)
	pivot.add_child(head)
	return pivot


func _build_welder_arm() -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(-1.18, 1.88, 0.18)
	var body := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.20
	bm.bottom_radius = 0.26
	bm.height = 0.96
	body.mesh = bm
	body.rotation = Vector3(0.0, 0.0, PI * 0.5)
	body.position = Vector3(-0.46, -0.10, 0.0)
	body.set_surface_override_material(0, _titanium_mat)
	pivot.add_child(body)

	var tip := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.10
	tm.bottom_radius = 0.18
	tm.height = 0.30
	tip.mesh = tm
	tip.rotation = Vector3(0.0, 0.0, PI * 0.5)
	tip.position = Vector3(-1.02, -0.10, 0.0)
	tip.set_surface_override_material(0, _bell_mat)
	pivot.add_child(tip)
	return pivot


func set_player_ref(player_node: Node3D) -> void:
	_player_ref = player_node


func set_claw_busy_checker(cb: Callable) -> void:
	_claw_mutex_cb = cb


## D-85 / D-92：按舱室重力倍率缩放 Boss 重力（1.0 = 34.0 m/s²，0.0 = 失重钳位防漂上天花板）
func set_gravity_ratio(g_ratio: float) -> void:
	gravity_ratio = clampf(g_ratio, 0.0, 2.5)
	arena_gravity = BASE_ARENA_GRAVITY * gravity_ratio


func wake_up() -> void:
	if is_defeated or state != BossState.DORMANT:
		return
	_enter_state(BossState.IDLE_STANCE, IDLE_DUR_P1)
	hp_changed.emit(hp, max_hp, phase)


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)


func get_hit_half_extents() -> Vector2:
	return HIT_HALF_EXTENTS


func get_attack_weight() -> StringName:
	return attack_weight


func allows_safe_bounce() -> bool:
	return true


## D-83 / Boss 重撞反馈：严禁被普通攻击踢飞，B+RB 只给利落短反弹并触发爪子激光锁！
func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 5.5, "grant_overcharge": true}


func is_grabbable_by_claw() -> bool:
	return not is_defeated and not is_claw_carried


## 仅在硬直/眩晕/跪地/转阶段或重冲撞收招瞬间无法主动闪避巨爪！
func is_claw_vulnerable() -> bool:
	if is_defeated or is_claw_carried:
		return false
	return (
		stun_timer > 0.0
		or is_kneeling
		or state == BossState.STUNNED
		or state == BossState.KNEEL_STAGGER
		or state == BossState.PHASE_TRANSITION
		or (state == BossState.CHARGE_RUSH and _state_timer <= 0.16)
	)


## 巨爪落爪预警时主动喷射闪避（除非处于硬直破绽！B+LB 重钟荡偏直接抓人，不走本函数）
func try_dodge_claw(threat_x: float, threat_radius: float = 3.15) -> bool:
	if is_defeated or is_claw_carried or is_claw_vulnerable():
		return false
	if (
		state == BossState.DORMANT
		or state == BossState.DODGE_CLAW
		or state == BossState.JUMP_RISE
		or state == BossState.JUMP_SLAM_DROP
		or state == BossState.CHARGE_LASER
		or state == BossState.CHARGE_RUSH
		or state == BossState.WRENCH_SWING
		or state == BossState.WELDER_FIRE
		or state == BossState.BELL_WINDUP
		or _dodge_cooldown > 0.0
	):
		return false
	if absf(global_position.x - threat_x) > threat_radius:
		return false

	# 优先背离巨爪落点方向；若贴近场地边缘则自动反向逃离，防止顶墙吃爪！
	var away_dir: float = 1.0 if global_position.x >= threat_x else -1.0
	var left_room: float = global_position.x - DECK_MIN_X
	var right_room: float = DECK_MAX_X - global_position.x
	if away_dir > 0.0 and right_room < 4.4 and left_room > right_room:
		away_dir = -1.0
	elif away_dir < 0.0 and left_room < 4.4 and right_room > left_room:
		away_dir = 1.0

	_dodge_dir = away_dir
	_facing = -away_dir
	_dodge_cooldown = DODGE_COOLDOWN
	_bell_pending_after_windup = false
	_skid_remaining = 0.0
	is_telegraphing = false
	is_parryable = false
	claw_dodges_done += 1

	var dist: float = DODGE_DISTANCE_P2 if phase == 2 else DODGE_DISTANCE_P1
	var dur: float = DODGE_DURATION_P2 if phase == 2 else DODGE_DURATION_P1
	velocity.x = _dodge_dir * (dist / dur)
	if is_on_floor() or global_position.y <= 0.12:
		velocity.y = DODGE_HOP_SPEED
	_enter_state(BossState.DODGE_CLAW, dur)
	_spawn_dodge_jet_puffs(-_dodge_dir)
	_spawn_popup("闪开!", Color(1.0, 0.92, 0.56))
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
	boss_feedback.emit("机甲喷射闪开巨爪！先打硬直（LB/B+LB/反吐/废料箱）再用 [Y] 抓！", Color(1.0, 0.88, 0.42))
	return true


## 当爪子激光锁被玩家撞击/甩脱或倒计时触发时，由舞台控制器呼唤 Boss 摇响胸铃！
func trigger_forced_bell_ring() -> void:
	if is_defeated or is_claw_carried:
		return
	real_bells_rung += 1
	play_bell_ring_pulse()


## 播放胸铃金色扩散波纹 + 清脆铃声（不重复累加 real_bells_rung，供锁爪释放等二次视觉呼应）
func play_bell_ring_pulse() -> void:
	if is_defeated:
		return
	_spawn_bell_ring_vfx(false)
	_spawn_popup("叮铃! 唤爪!", Color(1.0, 0.90, 0.30))
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()


## 查询当前是否正在播放真胸铃扩散波纹（供冒烟测试与 HUD 确认可见性）
func is_bell_ring_vfx_active() -> bool:
	return _bell_ring_progress < 0.99


func get_state_display_text() -> String:
	match state:
		BossState.DORMANT:
			return "待机检修"
		BossState.IDLE_STANCE:
			return "修船机甲巡步（X/J 2 · B+RB/撞箱触发激光锁）"
		BossState.WRENCH_WINDUP, BossState.WRENCH_SWING:
			return "重管钳轻扫（无激光 · 轻 LB 弹反 1.1s 眩晕）"
		BossState.WELDER_WINDUP, BossState.WELDER_FIRE:
			return "焊枪熔渣弹（LB 吞弹反吐 4 HP / 炸废料箱）"
		BossState.CHARGE_LASER, BossState.CHARGE_RUSH:
			return "红激光推土机冲！（B+LB 借力滑退 4.5m）"
		BossState.BELL_WINDUP:
			return "胸铃蓄力摇响！（P2 可打断！）"
		BossState.FAKE_BELL:
			return "假摇铃！（灰烟闷响，免费 X/J 输出！）"
		BossState.JUMP_RISE, BossState.JUMP_SLAM_DROP:
			return "重跳砸地！（巨响引巨爪到头顶！）"
		BossState.STUNNED:
			return "失衡破绽！（快输出或 Y 摇铃抓它！）"
		BossState.KNEEL_STAGGER:
			return "跪地硬直中！（快 [Y] 抓它或猛攻！）"
		BossState.DODGE_CLAW:
			return "喷射闪爪！（先打硬直再用 [Y] 抓！）"
		BossState.CLAW_CARRIED:
			return "被巨爪低空火花拖行！（快跳砍 +2 HP！）"
		BossState.PHASE_TRANSITION:
			return "P2 超载！双槽轮流过载 22 HP！"
		BossState.DEFEATED:
			return "✓ 机甲温和跪地（绿眸安息）"
	return "巡步中"


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hurt_cooldown = maxf(0.0, _hurt_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_dodge_cooldown = maxf(0.0, _dodge_cooldown - delta)
	_hop_cooldown = maxf(0.0, _hop_cooldown - delta)
	stun_timer = maxf(0.0, stun_timer - delta)
	_bell_ring_progress = minf(1.0, _bell_ring_progress + delta * 1.18)

	if is_defeated:
		_update_visuals(delta)
		return

	# 被巨爪低空火花拖拽期间，位置由舞台控制器直接接管
	if state == BossState.CLAW_CARRIED:
		velocity = Vector3.ZERO
		is_telegraphing = false
		is_parryable = false
		_update_visuals(delta)
		return

	_state_timer = maxf(0.0, _state_timer - delta)

	match state:
		BossState.DORMANT:
			velocity.x = 0.0
		BossState.IDLE_STANCE:
			_tick_idle_stance(delta)
		BossState.WRENCH_WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 28.0 * delta)
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"light"
			if _state_timer <= 0.0:
				_wrench_hit_done = false
				_enter_state(BossState.WRENCH_SWING, 0.28)
				is_telegraphing = true
				is_parryable = true
				attack_weight = &"light"
				if audio_chime != null:
					audio_chime.play_whip_slash()
		BossState.WRENCH_SWING:
			velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
			if not _wrench_hit_done and _state_timer <= 0.16:
				_wrench_hit_done = true
				_check_wrench_hit_player()
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_STANCE, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)
		BossState.WELDER_WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 28.0 * delta)
			_face_player()
			if _state_timer <= 0.0:
				_welder_left = 2
				_welder_cd = 0.0
				_enter_state(BossState.WELDER_FIRE, 1.15)
		BossState.WELDER_FIRE:
			velocity.x = move_toward(velocity.x, 0.0, 28.0 * delta)
			_face_player()
			_welder_cd -= delta
			if _welder_left > 0 and _welder_cd <= 0.0:
				_fire_slag_ball()
				_welder_left -= 1
				_welder_cd = WELDER_INTERVAL
			elif _welder_left <= 0 and _state_timer <= 0.30:
				_enter_state(BossState.IDLE_STANCE, 0.75 if phase == 1 else 0.58)
		BossState.CHARGE_LASER:
			velocity.x = move_toward(velocity.x, 0.0, 32.0 * delta)
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			if _state_timer <= 0.0:
				var spd: float = CHARGE_SPEED_P1 if phase == 1 else CHARGE_SPEED_P2
				velocity.x = _facing * spd
				if audio_chime != null:
					audio_chime.play_beetle_steam_chug()
				_enter_state(BossState.CHARGE_RUSH, 0.85)
				is_telegraphing = true
				is_parryable = true
				attack_weight = &"heavy"
		BossState.CHARGE_RUSH:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			if (global_position.x <= DECK_MIN_X + 0.15 and velocity.x < 0.0) or (global_position.x >= DECK_MAX_X - 0.15 and velocity.x > 0.0):
				velocity.x = 0.0
				camera_shake_requested.emit(0.22, 0.14)
				noise_emitted.emit(global_position.x)
				_spawn_popup("撞墙巨响!", Color(1.0, 0.86, 0.30))
				_enter_state(BossState.IDLE_STANCE, 0.68 if phase == 1 else 0.55)
			elif _state_timer <= 0.0:
				velocity.x *= 0.25
				_enter_state(BossState.IDLE_STANCE, 0.68 if phase == 1 else 0.55)
		BossState.BELL_WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 28.0 * delta)
			if _state_timer <= 0.0:
				if _bell_pending_after_windup:
					_bell_pending_after_windup = false
					_emit_real_bell()
				_enter_state(BossState.IDLE_STANCE, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)
		BossState.FAKE_BELL:
			velocity.x = move_toward(velocity.x, 0.0, 28.0 * delta)
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_STANCE, 0.55)
		BossState.JUMP_RISE:
			# 跃向场地中央制造砸地巨响（吸引空闲巨爪移向 Boss 头顶！）
			var dx: float = _jump_target_x - global_position.x
			velocity.x = clampf(dx * 2.8, -8.5, 8.5)
			if gravity_ratio <= 0.01:
				_zero_g_jump_timer -= delta
				velocity.y = clampf(velocity.y, 2.2, 6.5)
				if _zero_g_jump_timer <= 0.0 or global_position.y >= 4.6:
					_enter_state(BossState.JUMP_SLAM_DROP, 1.5)
					velocity.y = -JUMP_DROP_SPEED * 0.72
			elif velocity.y <= 0.0:
				_enter_state(BossState.JUMP_SLAM_DROP, 1.5)
				velocity.y = -JUMP_DROP_SPEED
		BossState.JUMP_SLAM_DROP:
			velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
			velocity.y = -JUMP_DROP_SPEED * (0.72 if gravity_ratio <= 0.01 else 1.0)
			if is_on_floor() or global_position.y <= 0.04:
				_on_jump_slam_impact()
		BossState.DODGE_CLAW:
			is_telegraphing = false
			is_parryable = false
			var d_dist: float = DODGE_DISTANCE_P2 if phase == 2 else DODGE_DISTANCE_P1
			var d_dur: float = DODGE_DURATION_P2 if phase == 2 else DODGE_DURATION_P1
			var d_prog: float = clampf(1.0 - (_state_timer / maxf(0.01, d_dur)), 0.0, 1.0)
			# 起步喷射加速 + 末段利落刹车（均值精确 1.0，保持总位移不变）
			var speed_curve: float = lerpf(1.52, 0.48, d_prog)
			velocity.x = _dodge_dir * (d_dist / d_dur) * speed_curve
			if _state_timer <= 0.0:
				velocity.x *= 0.25
				_enter_state(BossState.IDLE_STANCE, 0.62 if phase == 1 else 0.55)
		BossState.STUNNED, BossState.KNEEL_STAGGER:
			is_telegraphing = false
			is_parryable = false
			is_kneeling = (state == BossState.KNEEL_STAGGER)
			if _skid_remaining > 0.0:
				var step_spd: float = 11.5
				var step: float = minf(_skid_remaining, step_spd * delta)
				velocity.x = _skid_dir * (step / maxf(0.001, delta))
				_skid_remaining -= step
			else:
				velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
			if stun_timer <= 0.0 and _state_timer <= 0.0:
				is_kneeling = false
				_enter_state(BossState.IDLE_STANCE, 0.65 if phase == 1 else 0.55)
		BossState.PHASE_TRANSITION:
			velocity.x = move_toward(velocity.x, 0.0, 32.0 * delta)
			if _state_timer <= 0.0:
				is_kneeling = false
				_enter_state(BossState.IDLE_STANCE, 0.70)

	if state != BossState.JUMP_RISE and state != BossState.JUMP_SLAM_DROP:
		if gravity_ratio <= 0.01:
			# 失重模式下用轻微磁靴回拉，防止 Boss 漂死在天花板无法抓取
			if global_position.y > 0.08:
				velocity.y = maxf(velocity.y - 11.5 * delta, -9.0)
			elif velocity.y < 0.0:
				velocity.y = 0.0
		elif not is_on_floor():
			velocity.y = maxf(velocity.y - arena_gravity * delta, -28.0)
		elif velocity.y < 0.0:
			velocity.y = 0.0
	else:
		if state == BossState.JUMP_RISE and gravity_ratio > 0.01:
			velocity.y -= arena_gravity * delta

	velocity.z = 0.0
	move_and_slide()
	global_position.x = clampf(global_position.x, DECK_MIN_X, DECK_MAX_X)
	if global_position.y < 0.0:
		global_position.y = 0.0
	if gravity_ratio <= 0.01 and global_position.y > 5.2:
		global_position.y = 5.2
		velocity.y = minf(velocity.y, 0.0)
	global_position.z = 0.0
	_update_visuals(delta)


func _tick_idle_stance(delta: float) -> void:
	is_telegraphing = false
	is_parryable = false
	is_kneeling = false
	var spd: float = WALK_SPEED_P1 if phase == 1 else WALK_SPEED_P2
	if _player_ref != null and is_instance_valid(_player_ref):
		var dx: float = _player_ref.global_position.x - global_position.x
		_facing = 1.0 if dx >= 0.0 else -1.0
		var desired_dist: float = 5.0
		var grounded: bool = is_on_floor() or global_position.y <= 0.08
		if grounded and _hop_cooldown <= 0.0 and absf(dx) < 3.6:
			# 敏捷后撤侧跳，避免笨重站桩！
			var back_dir: float = -_facing
			if back_dir > 0.0 and (DECK_MAX_X - global_position.x) < 2.8:
				back_dir = -1.0
			elif back_dir < 0.0 and (global_position.x - DECK_MIN_X) < 2.8:
				back_dir = 1.0
			velocity.x = back_dir * (SIDE_HOP_SPEED_P2 if phase == 2 else SIDE_HOP_SPEED_P1)
			velocity.y = SIDE_HOP_VY
			_hop_cooldown = SIDE_HOP_COOLDOWN_P2 if phase == 2 else SIDE_HOP_COOLDOWN_P1
			_spawn_dodge_jet_puffs(-back_dir, 3)
		elif grounded:
			if absf(dx) > desired_dist + 0.6:
				velocity.x = move_toward(velocity.x, _facing * spd, 28.0 * delta)
			elif absf(dx) < desired_dist - 1.2:
				velocity.x = move_toward(velocity.x, -_facing * spd * 0.85, 28.0 * delta)
			else:
				# 轻巧横向游走微调，保持机体灵动且有分量感
				var weave: float = sin(_anim_time * 2.6)
				velocity.x = move_toward(velocity.x, weave * spd * 0.44, 20.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
	if _state_timer <= 0.0:
		_trigger_next_move()


func _is_claw_busy_for_mutex() -> bool:
	return _claw_mutex_cb.is_valid() and bool(_claw_mutex_cb.call())


func _trigger_next_move() -> void:
	var cycle: Array[StringName] = MOVE_CYCLE_P1 if phase == 1 else MOVE_CYCLE_P2
	var move_name: StringName
	if _bell_retry_pending:
		# 上次摇铃因巨爪冷却只跳过一次，本回合优先重试，绝不埋没到下一整轮！
		_bell_retry_pending = false
		if not _is_claw_busy_for_mutex():
			move_name = &"BELL_CALL_CLAW"
		else:
			move_name = cycle[_next_move_idx % cycle.size()]
			_next_move_idx += 1
	else:
		move_name = cycle[_next_move_idx % cycle.size()]
		_next_move_idx += 1
	_face_player()

	# 互斥锁：巨爪正在锁定/落爪期间绝不发动推土机红激光冲撞！
	if move_name == &"BULLDOZER_CHARGE" and _is_claw_busy_for_mutex():
		move_name = &"WRENCH_SWIPE"
	# 若巨爪恰好处于忙碌/冷却中，仅跳过一次并挂起下次重试，避免摇铃永久沉底
	if move_name == &"BELL_CALL_CLAW" and _is_claw_busy_for_mutex():
		_bell_retry_pending = true
		move_name = &"WELDER_SHOT"

	match move_name:
		&"WRENCH_SWIPE":
			start_wrench_swipe()
		&"WELDER_SHOT":
			start_welder_shot()
		&"BULLDOZER_CHARGE":
			start_bulldozer_charge()
		&"BELL_CALL_CLAW":
			start_bell_call_claw()
		&"FAKE_BELL_RING":
			start_fake_bell_ring()
		&"JUMP_SLAM":
			start_jump_slam()


func start_wrench_swipe() -> void:
	_face_player()
	wrench_swipes_done += 1
	_enter_state(BossState.WRENCH_WINDUP, WRENCH_WINDUP_P1 if phase == 1 else WRENCH_WINDUP_P2)
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"light"
	boss_feedback.emit("重管钳蓄力（无激光）：轻 [LB] 弹反 → 1.1s 眩晕！", Color(0.96, 0.94, 0.72))


func start_welder_shot() -> void:
	_face_player()
	_enter_state(BossState.WELDER_WINDUP, WELDER_WINDUP_DUR)
	boss_feedback.emit("焊枪熔渣球！[LB] 吞弹 1.0s 时停反吐 4 HP / 炸废料箱！", Color(1.0, 0.68, 0.24))


func start_bulldozer_charge() -> void:
	_face_player()
	bulldozer_charges_done += 1
	_enter_state(BossState.CHARGE_LASER, CHARGE_LASER_P1 if phase == 1 else CHARGE_LASER_P2)
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"heavy"
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
	boss_feedback.emit("红激光推土机冲！（B+LB 借力滑退 4.5m 或高速闪避！）", Color(1.0, 0.28, 0.24))


func start_bell_call_claw() -> void:
	_face_player()
	if phase == 2:
		_bell_pending_after_windup = true
		_enter_state(BossState.BELL_WINDUP, BELL_INTERRUPT_WINDUP_P2)
		boss_feedback.emit("Boss 胸铃蓄力！0.65s 内 [X/J] 或撞击可打断！", Color(1.0, 0.86, 0.30))
	else:
		_bell_pending_after_windup = false
		_emit_real_bell()
		_enter_state(BossState.BELL_WINDUP, 0.45)
		boss_feedback.emit("叮铃！Boss 摇响胸铃召唤巨爪斜瞄锁定！", Color(1.0, 0.88, 0.28))


func start_fake_bell_ring() -> void:
	_face_player()
	fake_bells_rung += 1
	_enter_state(BossState.FAKE_BELL, 0.62)
	_spawn_fake_smoke_puff()
	if audio_chime != null:
		audio_chime.play_guard_break_clack()
	bell_rung.emit(global_position.x, true)
	boss_feedback.emit("灰烟闷响·假摇铃！别慌按 LB，免费 X/J 猛砍！", Color(0.76, 0.80, 0.86))


func start_jump_slam() -> void:
	_jump_target_x = 0.0
	jump_slams_done += 1
	_zero_g_jump_timer = 0.55
	var rise_vy: float = 6.2 if gravity_ratio <= 0.01 else JUMP_RISE_SPEED
	velocity = Vector3(0.0, rise_vy, 0.0)
	_enter_state(BossState.JUMP_RISE, 1.6)
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
	boss_feedback.emit("机甲跃起砸地！跳躲低波，巨响会把巨爪引到它头顶！", Color(1.0, 0.84, 0.34))


func _emit_real_bell() -> void:
	real_bells_rung += 1
	_spawn_bell_ring_vfx(false)
	_spawn_popup("叮铃! 唤爪!", Color(1.0, 0.90, 0.30))
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()
	bell_rung.emit(global_position.x, false)


func _on_jump_slam_impact() -> void:
	global_position.y = 0.0
	velocity = Vector3.ZERO
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	camera_shake_requested.emit(0.38, 0.24)
	shockwave_requested.emit(Vector3(global_position.x, 0.32, 0.0))
	noise_emitted.emit(global_position.x)
	_spawn_popup("巨响! 引爪!", Color(1.0, 0.88, 0.34))
	_enter_state(BossState.IDLE_STANCE, 0.82 if phase == 1 else 0.62)


func _check_wrench_hit_player() -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		return
	var dx: float = (_player_ref.global_position.x - global_position.x) * _facing
	var dy: float = absf(_player_ref.global_position.y - 1.4)
	if dx >= -0.4 and dx <= 3.1 and dy <= 1.65:
		if _player_ref.has_method("take_damage"):
			_player_ref.call("take_damage", 1, Vector3(_facing, 0.35, 0.0), &"wrench_swipe")


func _fire_slag_ball() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := EnemyProjectile.new()
	proj.name = "MoltenSlagBall"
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
	mat.albedo_color = Color(1.0, 0.44, 0.12)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.32, 0.06)
	mat.emission_energy_multiplier = 2.6
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	proj.global_position = Vector3(global_position.x + _facing * 1.35, 1.18, 0.0)
	var dir_x: float = _facing
	if _player_ref != null and is_instance_valid(_player_ref):
		dir_x = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
	var spd: float = 8.2 if phase == 1 else 9.8
	proj.velocity = Vector3(dir_x * spd, 0.0, 0.0)
	welder_shots_fired += 1
	if audio_chime != null:
		audio_chime.play_flipper_snap()
	projectile_spawned.emit(proj)


## 巨爪抓中 Boss 开始低空火花拖拽！
func begin_claw_drag() -> void:
	if is_defeated:
		return
	is_claw_carried = true
	is_grabbed = true
	is_kneeling = false
	is_telegraphing = false
	is_parryable = false
	_bell_pending_after_windup = false
	velocity = Vector3.ZERO
	_set_body_collider_disabled(true)
	_enter_state(BossState.CLAW_CARRIED, 99.0)
	_spawn_popup("抓获修船机甲!", Color(1.0, 0.72, 0.18))


## 巨爪拖入槽位重摔结算：P1 18 HP / P2 超载 22 HP + 跪地硬直 1.8s / 1.6s！
func apply_pit_slam(damage: int = PIT_SLAM_DAMAGE, pit_x: float = 13.0) -> int:
	if is_defeated:
		return 0
	is_claw_carried = false
	is_grabbed = false
	pit_slams_taken += 1
	_set_body_collider_disabled(false)
	var return_x: float = clampf(pit_x + (-4.4 if pit_x >= 0.0 else 4.4), DECK_MIN_X, DECK_MAX_X)
	global_position = Vector3(return_x, 0.0, 0.0)
	velocity = Vector3.ZERO
	var applied: int = _apply_damage_with_phase_gate(damage)
	_hurt_flash_timer = 0.36
	var tag: String = "-%d 过载爆槽!!" % applied if damage > PIT_SLAM_DAMAGE else "-%d 入槽重摔!!" % applied
	if applied == 0 and phase == 1 and hp <= PHASE_2_THRESHOLD:
		tag = "超载锁血! 进 P2!"
	_spawn_popup(tag, Color(1.0, 0.56, 0.14))

	if hp <= 0:
		_trigger_defeat(return_x)
		return applied
	if phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
		return applied

	var kneel_dur: float = PIT_STAGGER_P1 if phase == 1 else PIT_STAGGER_P2
	stun_timer = kneel_dur
	is_kneeling = true
	_enter_state(BossState.KNEEL_STAGGER, kneel_dur)
	return applied


## 严格 5 参数兼容 eevo_player.gd 与 EnemyProjectile
func take_damage(amount: int, hit_dir: Vector3, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated:
		return false
	if not ignore_cooldown and _hurt_cooldown > 0.0:
		return false

	# P2 摇铃 0.65s 前摇期间受到任意攻击即打断！
	if state == BossState.BELL_WINDUP and _bell_pending_after_windup:
		_bell_pending_after_windup = false
		_spawn_popup("打断摇铃!", Color(0.46, 0.98, 1.0))
		_enter_state(BossState.STUNNED, 0.9)
		stun_timer = 0.9

	var final_dmg: int = amount
	match hit_source:
		&"whip":
			final_dmg = WHIP_DAMAGE
			if is_claw_carried:
				drag_slashes_taken += 1
				_spawn_popup("-%d 追砍!" % final_dmg, Color(1.0, 0.92, 0.30))
			else:
				_spawn_popup("-%d" % final_dmg, Color(1.0, 0.96, 0.84))
		&"swallow_shot":
			final_dmg = SWALLOW_SHOT_DAMAGE
			_spawn_popup("-%d 熔渣反吐!" % final_dmg, Color(0.46, 1.0, 0.92))
		&"crate_blast":
			final_dmg = CRATE_BLAST_DAMAGE
			_spawn_popup("-%d 废料箱爆轰!" % final_dmg, Color(1.0, 0.62, 0.18))
		_:
			_spawn_popup("-%d" % final_dmg, Color(1.0, 0.84, 0.36))

	var applied: int = _apply_damage_with_phase_gate(final_dmg)
	_hurt_cooldown = 0.18 if is_claw_carried else 0.22
	_hurt_flash_timer = 0.16
	if audio_chime != null:
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.16 if hit_source == &"crate_blast" else 0.10, 0.09)

	# D-84：撞击类攻击（B+RB / 黑铁球 / 废料箱爆轰）通知舞台控制器触发巨爪激光锁！
	var is_impact: bool = (
		hit_source == &"iron_ball"
		or hit_source == &"orange_bounce"
		or hit_source == &"orange_parry_boost"
		or hit_source == &"crate_blast"
	)
	if is_impact and not is_claw_carried:
		impact_hit_received.emit(hit_source)

	if hp <= 0:
		_trigger_defeat(global_position.x)
		return applied > 0

	if not is_claw_carried and phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
		return true

	if not is_claw_carried and (cause_stun or hit_source == &"crate_blast" or hit_source == &"swallow_shot"):
		var stun_dur: float = 0.9
		if hit_source == &"crate_blast":
			stun_dur = CRATE_STUN_DURATION
		elif hit_source == &"swallow_shot":
			stun_dur = SLAG_STUN_DURATION
		apply_stun(stun_dur, Vector3.ZERO)
	return true


## P1 硬锁半血门限 48 HP（绝不跳过 P2 体验！）
func _apply_damage_with_phase_gate(dmg: int) -> int:
	var prev_hp: int = hp
	var target_hp: int = maxi(0, hp - dmg)
	if phase == 1 and target_hp < PHASE_2_THRESHOLD:
		target_hp = PHASE_2_THRESHOLD
	hp = target_hp
	last_damage_dealt = prev_hp - hp
	hp_changed.emit(hp, max_hp, phase)
	return last_damage_dealt


## 轻 LB 弹反近身管钳轻扫 → 1.1s 眩晕
func on_parried(_from_pos: Vector3, _parry_tier: StringName = &"light") -> void:
	if is_defeated or is_claw_carried:
		return
	apply_stun(1.1, Vector3.ZERO)
	_spawn_popup("弹反 1.1s 破绽!", Color(1.0, 0.94, 0.36))
	boss_feedback.emit("轻 LB 弹反成功！修船机甲硬直 1.1s！", Color(1.0, 0.92, 0.34))


## B+LB 重钟弹反推土机冲撞 → 借油污甲板惯性滑退 ~4.5m + 1.2s 眩晕 + D-84 触发激光锁！
func on_heavy_parried(from_pos: Vector3, _aim_dir: Vector3) -> void:
	if is_defeated or is_claw_carried:
		return
	skids_taken += 1
	_skid_dir = 1.0 if global_position.x >= from_pos.x else -1.0
	_skid_remaining = CHARGE_SKID_DISTANCE
	apply_stun(1.2, Vector3.ZERO)
	_spawn_popup("借力滑退 4.5m!", Color(1.0, 0.80, 0.22))
	boss_feedback.emit("B+LB 借力滑退 4.5m + 1.2s 硬直！（留意头顶激光锁！）", Color(1.0, 0.82, 0.24))
	impact_hit_received.emit(&"heavy_parry")


func apply_stun(duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated or is_claw_carried:
		return
	stun_timer = maxf(stun_timer, duration)
	is_telegraphing = false
	is_parryable = false
	_bell_pending_after_windup = false
	_enter_state(BossState.STUNNED, duration)


func _enter_phase_2() -> void:
	phase = 2
	is_telegraphing = false
	is_parryable = false
	_bell_pending_after_windup = false
	_next_move_idx = 0
	_bell_retry_pending = false
	_apply_phase_visuals()
	_enter_state(BossState.PHASE_TRANSITION, 1.0)
	_spawn_popup("P2 超载启动!", Color(1.0, 0.34, 0.20))
	phase_changed.emit(phase)
	boss_feedback.emit("半血硬锁 48 HP！进入 P2（仍只 1 只爪 · 槽位每 6s 轮流过载 22 HP！）", Color(1.0, 0.44, 0.28))


func _trigger_defeat(drop_x: float) -> void:
	is_defeated = true
	permanently_defeated = true
	is_claw_carried = false
	is_grabbed = false
	is_kneeling = true
	is_telegraphing = false
	is_parryable = false
	_bell_pending_after_windup = false
	stun_timer = 0.0
	_skid_remaining = 0.0
	velocity = Vector3.ZERO
	_set_body_collider_disabled(false)
	global_position = Vector3(clampf(drop_x, DECK_MIN_X, DECK_MAX_X), 0.0, 0.0)
	state = BossState.DEFEATED
	if _eye_mat != null:
		_eye_mat.albedo_color = Color(0.28, 0.94, 0.56)
		_eye_mat.emission = Color(0.24, 0.96, 0.54)
		_eye_mat.emission_energy_multiplier = 2.0
	if _status_label != null:
		_status_label.text = "✓ 修船机甲 · 绿眸安息"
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
	is_claw_carried = false
	is_grabbed = false
	is_flung = false
	is_kneeling = false
	stun_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	last_damage_dealt = 0
	pit_slams_taken = 0
	drag_slashes_taken = 0
	real_bells_rung = 0
	fake_bells_rung = 0
	jump_slams_done = 0
	bulldozer_charges_done = 0
	wrench_swipes_done = 0
	welder_shots_fired = 0
	skids_taken = 0
	claw_dodges_done = 0
	_next_move_idx = 0
	_hurt_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_welder_left = 0
	_welder_cd = 0.0
	_wrench_hit_done = false
	_skid_remaining = 0.0
	_dodge_dir = 1.0
	_dodge_cooldown = 0.0
	_hop_cooldown = 0.9
	_bell_pending_after_windup = false
	_bell_retry_pending = false
	_bell_ring_progress = 1.0
	_steam_vent_timer = 0.0
	_zero_g_jump_timer = 0.0
	_facing = -1.0
	global_position = _home_pos
	velocity = Vector3.ZERO
	_set_body_collider_disabled(false)
	if _status_label != null:
		_status_label.visible = false
	if _vulnerable_ring != null:
		_vulnerable_ring.visible = false
	_apply_phase_visuals()
	_enter_state(BossState.IDLE_STANCE, IDLE_DUR_P1)
	hp_changed.emit(hp, max_hp, phase)


func _set_body_collider_disabled(disabled: bool) -> void:
	var col := get_node_or_null("BodyCollider") as CollisionShape3D
	if col != null:
		col.set_deferred("disabled", disabled)


func _enter_state(new_state: BossState, duration: float) -> void:
	state = new_state
	_state_timer = duration
	if new_state != BossState.WRENCH_WINDUP and new_state != BossState.WRENCH_SWING and new_state != BossState.CHARGE_LASER and new_state != BossState.CHARGE_RUSH:
		is_telegraphing = false
		is_parryable = false


func _face_player() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0


func _apply_phase_visuals() -> void:
	if _torso_mat != null:
		_torso_mat.albedo_color = Color(0.90, 0.92, 0.94) if phase == 1 else Color(0.86, 0.78, 0.76)
	if _eye_mat != null and not is_defeated:
		_eye_mat.albedo_color = Color(1.0, 0.66, 0.14) if phase == 1 else Color(1.0, 0.34, 0.12)
		_eye_mat.emission = Color(1.0, 0.60, 0.10) if phase == 1 else Color(1.0, 0.24, 0.08)
		_eye_mat.emission_energy_multiplier = 2.6 if phase == 1 else 3.4


func _spawn_bell_ring_vfx(_is_fake: bool) -> void:
	_bell_ring_progress = 0.0


func _spawn_dodge_jet_puffs(puff_dir: float, count: int = 5) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.92, 0.64, 0.88)
	var fade_tw := create_tween()
	fade_tw.tween_property(mat, "albedo_color:a", 0.0, 0.36)
	for i in range(count):
		var puff := MeshInstance3D.new()
		puff.mesh = sm
		puff.set_surface_override_material(0, mat)
		puff.top_level = true
		parent_node.add_child(puff)
		var origin := Vector3(global_position.x + puff_dir * 0.6, global_position.y + 0.9 + randf_range(-0.3, 0.5), 0.45)
		puff.global_position = origin
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "global_position", origin + Vector3(puff_dir * randf_range(1.4, 2.8), randf_range(-0.1, 0.9), 0.0), 0.36)
		tw.tween_property(puff, "scale", Vector3(1.65, 1.65, 1.65), 0.36)
		tw.chain().tween_callback(puff.queue_free)


func _spawn_stagger_steam() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.92, 0.96, 0.98, 0.62)
	var fade_tw := create_tween()
	fade_tw.tween_property(mat, "albedo_color:a", 0.0, 0.55)
	for side in [-1.0, 1.0]:
		var puff := MeshInstance3D.new()
		puff.mesh = sm
		puff.set_surface_override_material(0, mat)
		puff.top_level = true
		parent_node.add_child(puff)
		var origin := Vector3(global_position.x + side * 0.95, global_position.y + 2.35, 0.25)
		puff.global_position = origin
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "global_position", origin + Vector3(side * randf_range(0.35, 0.85), randf_range(1.1, 1.8), 0.0), 0.55)
		tw.tween_property(puff, "scale", Vector3(1.65, 1.65, 1.65), 0.55)
		tw.chain().tween_callback(puff.queue_free)


func _spawn_fake_smoke_puff() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var sm := SphereMesh.new()
	sm.radius = 0.34
	sm.height = 0.68
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.42, 0.44, 0.46, 0.85)
	mat.roughness = 0.95
	var fade_tw := create_tween()
	fade_tw.tween_property(mat, "albedo_color:a", 0.0, 0.65)
	for i in range(4):
		var puff := MeshInstance3D.new()
		puff.mesh = sm
		puff.set_surface_override_material(0, mat)
		puff.top_level = true
		parent_node.add_child(puff)
		puff.global_position = Vector3(global_position.x + _facing * 0.5 + randf_range(-0.4, 0.4), 1.8 + randf_range(-0.2, 0.3), 0.7)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "global_position:y", puff.global_position.y + 1.4, 0.65)
		tw.tween_property(puff, "scale", Vector3(1.8, 1.8, 1.8), 0.65)
		tw.chain().tween_callback(puff.queue_free)


func _update_visuals(delta: float) -> void:
	if _visual_root != null:
		_visual_root.scale.x = 1.0 if _facing >= 0.0 else -1.0

	if _torso_mat != null:
		if _hurt_flash_timer > 0.0:
			_torso_mat.emission_enabled = true
			_torso_mat.emission = Color(1.0, 0.92, 0.54)
			_torso_mat.emission_energy_multiplier = 2.2
		elif state == BossState.PHASE_TRANSITION:
			_torso_mat.emission_enabled = true
			_torso_mat.emission = Color(1.0, 0.36, 0.14)
			_torso_mat.emission_energy_multiplier = 1.8
		else:
			_torso_mat.emission_enabled = false

	# 温和跪地姿态 / 被拖行摇摆 / 巡步微晃
	if _body_pivot != null:
		if is_defeated:
			_body_pivot.position.y = lerpf(_body_pivot.position.y, -0.58, minf(1.0, delta * 5.0))
			_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, -0.18, minf(1.0, delta * 5.0))
		elif is_kneeling:
			_body_pivot.position.y = lerpf(_body_pivot.position.y, -0.44, minf(1.0, delta * 12.0))
			_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, -0.14, minf(1.0, delta * 12.0))
		elif is_claw_carried:
			_body_pivot.position.y = lerpf(_body_pivot.position.y, 0.0, minf(1.0, delta * 12.0))
			_body_pivot.rotation.z = sin(_anim_time * 16.0) * 0.12
		elif state == BossState.CHARGE_LASER:
			_body_pivot.position.y = -0.14
			_body_pivot.rotation.z = -0.12
		elif state == BossState.DODGE_CLAW:
			_body_pivot.position.y = 0.08
			_body_pivot.rotation.z = -0.28 * _dodge_dir * (1.0 if _facing >= 0.0 else -1.0)
		elif state == BossState.STUNNED:
			_body_pivot.position.y = -0.10
			_body_pivot.rotation.z = sin(_anim_time * 11.0) * 0.10
		else:
			_body_pivot.position.y = lerpf(_body_pivot.position.y, absf(sin(_anim_time * 4.5)) * 0.06, minf(1.0, delta * 10.0))
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, 0.0, minf(1.0, delta * 12.0))

	if _leg_l != null and _leg_r != null:
		var walk_amp: float = clampf(absf(velocity.x) / 5.0, 0.0, 1.0) * 0.42
		if is_defeated or is_kneeling:
			_leg_l.rotation.z = lerpf(_leg_l.rotation.z, 0.55, minf(1.0, delta * 6.0))
			_leg_r.rotation.z = lerpf(_leg_r.rotation.z, -0.45, minf(1.0, delta * 6.0))
		elif is_claw_carried:
			# 被巨爪吊起拖行时双脚滑稽乱蹬！
			_leg_l.rotation.z = sin(_anim_time * 24.0) * 0.68
			_leg_r.rotation.z = -sin(_anim_time * 24.0 + 0.6) * 0.68
		else:
			_leg_l.rotation.z = sin(_anim_time * 9.0) * walk_amp
			_leg_r.rotation.z = -sin(_anim_time * 9.0) * walk_amp

	if _arm_wrench != null:
		if state == BossState.WRENCH_WINDUP:
			_arm_wrench.rotation.z = lerpf(_arm_wrench.rotation.z, 1.25, minf(1.0, delta * 14.0))
		elif state == BossState.WRENCH_SWING:
			_arm_wrench.rotation.z = lerpf(_arm_wrench.rotation.z, -0.95, minf(1.0, delta * 24.0))
		else:
			_arm_wrench.rotation.z = lerp_angle(_arm_wrench.rotation.z, sin(_anim_time * 3.0) * 0.10, minf(1.0, delta * 10.0))

	# 推土机冲撞水平红激光（D-83 统一语言）
	if _laser_line != null:
		var show_laser: bool = state == BossState.CHARGE_LASER
		_laser_line.visible = show_laser
		if show_laser:
			var beam_len: float = 16.0
			_laser_line.scale = Vector3(beam_len, 1.0 + 0.35 * sin(_anim_time * 40.0), 1.0)
			_laser_line.position = Vector3(beam_len * 0.5 + 0.8, 1.35, 0.55)

	# 胸铃双层金色扩散环 + 胸钟明显摇晃发光
	var active_ring: bool = _bell_ring_progress < 0.99
	if _bell_ring_mesh != null:
		_bell_ring_mesh.visible = active_ring
		if active_ring:
			var s: float = lerpf(0.6, 10.5, _bell_ring_progress)
			_bell_ring_mesh.scale = Vector3(s, s, 1.0)
			_bell_ring_mat.albedo_color.a = (1.0 - _bell_ring_progress) * 0.95
	if _bell_ring_mesh_2 != null:
		var p2: float = clampf((_bell_ring_progress - 0.14) / 0.86, 0.0, 1.0)
		_bell_ring_mesh_2.visible = active_ring and _bell_ring_progress > 0.14
		if _bell_ring_mesh_2.visible:
			var s2: float = lerpf(0.5, 7.6, p2)
			_bell_ring_mesh_2.scale = Vector3(s2, s2, 1.0)
			_bell_ring_mat_2.albedo_color.a = (1.0 - p2) * 0.88

	if _chest_bell != null:
		if state == BossState.FAKE_BELL:
			# 假摇铃：灰烟卡壳乱颤，与金光真摇铃形成搞笑反差
			_chest_bell.position = Vector3(sin(_anim_time * 32.0) * 0.05, 1.71 + cos(_anim_time * 22.0) * 0.03, 0.70)
			_chest_bell.scale = Vector3(0.92, 0.88, 0.92)
		elif state == BossState.BELL_WINDUP or active_ring:
			var shake_x: float = sin(_anim_time * 48.0) * 0.10
			var swell: float = 1.24 if state == BossState.BELL_WINDUP else lerpf(1.30, 1.0, _bell_ring_progress)
			_chest_bell.position = Vector3(shake_x, 1.74, 0.78)
			_chest_bell.scale = Vector3.ONE * swell
		else:
			_chest_bell.position = Vector3(0.0, 1.74, 0.72)
			_chest_bell.scale = Vector3.ONE

	if _bell_mat != null:
		if state == BossState.FAKE_BELL:
			_bell_mat.albedo_color = Color(0.46, 0.48, 0.50)
			_bell_mat.emission_energy_multiplier = 0.0
		else:
			_bell_mat.albedo_color = Color(0.92, 0.72, 0.28)
			var bell_glow: float = 4.6 if state == BossState.BELL_WINDUP else (lerpf(4.2, 0.45, _bell_ring_progress) if active_ring else 0.45)
			_bell_mat.emission_energy_multiplier = bell_glow

	if _warn_halo != null:
		_warn_halo.visible = state == BossState.WRENCH_WINDUP or state == BossState.WRENCH_SWING
		if _warn_halo.visible:
			var ws: float = 1.0 + 0.10 * sin(_anim_time * 24.0)
			_warn_halo.scale = Vector3(ws, ws, 1.0)

	var vuln: bool = is_claw_vulnerable()
	if vuln and not is_defeated:
		_steam_vent_timer -= delta
		if _steam_vent_timer <= 0.0:
			_steam_vent_timer = 0.26
			_spawn_stagger_steam()
	else:
		_steam_vent_timer = 0.0
	if _eye_mat != null and not is_defeated:
		if state == BossState.STUNNED or state == BossState.KNEEL_STAGGER:
			_eye_mat.emission_energy_multiplier = 0.8 + 1.8 * absf(sin(_anim_time * 28.0))
		else:
			_eye_mat.emission_energy_multiplier = 2.6 if phase == 1 else 3.4
	if _orange_handle_mat != null:
		if vuln:
			var flash_pulse: float = 0.5 + 0.5 * sin(_anim_time * 24.0)
			_orange_handle_mat.albedo_color = Color(1.0, 0.72, 0.14).lerp(Color(1.0, 0.96, 0.42), flash_pulse)
			_orange_handle_mat.emission = Color(1.0, 0.88, 0.24)
			_orange_handle_mat.emission_energy_multiplier = lerpf(2.2, 4.6, flash_pulse)
		else:
			_orange_handle_mat.albedo_color = Color(1.0, 0.44, 0.08)
			_orange_handle_mat.emission = Color(1.0, 0.38, 0.06)
			_orange_handle_mat.emission_energy_multiplier = 0.75

	if _vulnerable_ring != null:
		_vulnerable_ring.visible = vuln
		if vuln:
			var rs: float = 1.0 + 0.12 * sin(_anim_time * 18.0)
			_vulnerable_ring.scale = Vector3(rs, rs, 1.0)
			_vulnerable_ring.rotation.z += delta * 2.5
			if _vulnerable_ring_mat != null:
				_vulnerable_ring_mat.albedo_color.a = 0.62 + 0.32 * sin(_anim_time * 24.0)

	if _stun_stars != null:
		_stun_stars.visible = vuln
		if _stun_stars.visible:
			_stun_stars.rotation.y += delta * 6.0

	if _status_label != null and not is_defeated:
		if is_claw_carried:
			_status_label.text = "[跳砍 +2 HP!]"
			_status_label.modulate = Color(1.0, 0.92, 0.30)
			_status_label.visible = true
		elif state == BossState.CHARGE_LASER:
			_status_label.text = "[B+LB 借力滑退]"
			_status_label.modulate = Color(1.0, 0.32, 0.24)
			_status_label.visible = true
		elif state == BossState.WRENCH_WINDUP:
			_status_label.text = "[轻 LB 弹反]"
			_status_label.modulate = Color(1.0, 0.96, 0.72)
			_status_label.visible = true
		elif state == BossState.DODGE_CLAW:
			_status_label.text = "闪开!"
			_status_label.modulate = Color(1.0, 0.92, 0.56)
			_status_label.visible = true
		elif vuln:
			_status_label.text = "硬直! 快 [Y] 抓!"
			_status_label.modulate = Color(1.0, 0.92, 0.26)
			_status_label.visible = true
		else:
			_status_label.visible = false


func _spawn_popup(text: String, color: Color) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 40
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 7
	lbl.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	lbl.modulate = color
	if _sys_font != null:
		lbl.font = _sys_font
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = Vector3(global_position.x, global_position.y + 3.45, 0.75)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 0.95, 0.80).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.80).set_delay(0.25)
	tw.chain().tween_callback(lbl.queue_free)
