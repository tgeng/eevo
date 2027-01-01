class_name BossRollerBeetle
extends CharacterBody3D

## #1 Boss「铆钉滚筒兽」（赤铜试航弹射厅）
## 独立脚本，严禁 extends TestEnemy（避免继承测试小怪的硬编码坠刺区间与 2.0s 傻站眩晕）！
##
## 已对齐 exp-22 v2 + Critic R2 最终数值：
## - 总血量 44 HP（P1 22 / P2 22 硬锁转阶段）
## - 背壳 = 黄铜厚箍扣封的瓷盖（2 点耐久）：X/J 打完整/裂瓷盖 = 0 伤铁声 + 短浮字“太硬！用铁球/反吐”（仍可下劈 pogo）
## - ★ 高光 1：LB 精准弹反「叮铃冲刺」→ 失控滑撞最近底橙墙（P2 若锁底闸则当场震开铁闸！）→ 直接翻肚皮 + 3 撞墙核伤
## - ★ 高光 2：D-60 吞火星铆钉弹 360° 反吐砸背盖 → 无视铜箍 1 击必碎掀翻 + 3 核伤
## - 翻肚皮每次最多吃 1 次 B/F 铁球重砸（6 伤 + 1 爆槽，玩家 vy=11.5 且不覆写 vx），后留 0.45s X/J 补刀尾窗即起身（0.5s 无敌）
## - Boss 级 LB 弹反震慑较短（0.75s），LT 大招绝不覆盖翻肚皮计时
## - 击败设 permanently_defeated = true，SaveBell / EscapeTrigger 均不复活；展开铁铲成永久跳坡 + 奶白合格旗

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal lid_changed(lid_left: int, max_lid_val: int)
signal phase_changed(new_phase: int)
signal shutters_requested(active: bool, duration: float)
signal shutter_slammed_open(side: int)
signal defeated_outro_started
signal victory_ramp_ready
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)

enum BossState {
	DORMANT,
	INTRO,
	SLOW_ROLL,
	DASH_TELEGRAPH,
	DASH_CHARGE,
	DASH_SLIDE_CRASH,
	RIVET_TELEGRAPH,
	RIVET_FIRE,
	JUMP_TELEGRAPH,
	JUMP_AIR,
	JUMP_RECOVERY,
	EAR_LOCK_TELEGRAPH,
	STUN_BRIEF,
	FLIPPED,
	FLIP_TAIL_WINDOW,
	GET_UP_INVULN,
	PHASE_TRANSITION,
	VICTORY_OUTRO,
	DEFEATED,
}

const MAX_HP: int = 44
const PHASE_2_THRESHOLD: int = 22
const LID_MAX_HP: int = 2
const ACTIVE_MIN_X: float = -5.6
const ACTIVE_MAX_X: float = 5.6
const WALL_CRASH_X: float = 8.45
const VICTORY_PARK_X: float = 7.8
const FLIP_BELLY_HEAVY_DAMAGE: int = 6
const FLIP_BELLY_BOUNCE_VY: float = 11.5
const FLIP_TAIL_WINDOW_SEC: float = 0.45
const GET_UP_INVULN_SEC: float = 0.50
const BRIEF_PARRY_STUN_SEC: float = 0.75

# 对外鸭子类型契约（供 EevoPlayer 与 SaveBell 查询）
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var lid_hp: int = LID_MAX_HP
var phase: int = 1
var is_defeated: bool = false
var permanently_defeated: bool = false
var is_telegraphing: bool = false
var is_parryable: bool = false
var is_grabbed: bool = false
var is_flung: bool = false
var stun_timer: float = 0.0

var retry_fast_mode: bool = false
var audio_chime: AudioChime = null
var shutters_active_l: bool = false
var shutters_active_r: bool = false
var state: BossState = BossState.DORMANT

var _player_ref: Node3D = null
var _home_pos: Vector3 = Vector3(1.6, 0.0, 0.0)
var _facing: float = -1.0
var _state_timer: float = 0.0
var _anim_time: float = 0.0
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _roll_pause_timer: float = 0.0
var _roll_dir: float = -1.0
var _next_action_index: int = 0
var _rivets_left_to_fire: int = 0
var _rivet_gap_timer: float = 0.0
var _dash_travel_left: float = 0.0
var _crash_dir: float = -1.0
var _jump_target_x: float = 0.0
var _jump_vy: float = 0.0
var _jump_hang_timer: float = 0.0
var _jump_phase: int = 0 # 0=上升 1=滞空 2=砸下
var _belly_heavy_slam_used: bool = false
var _flip_bonus_sec: float = 0.0
var _last_heavy_response: Dictionary = {"preserve_vx": false, "bounce_vy": -1.0, "grant_overcharge": true}
var _rejected_heavy_bounce_vy: float = 0.0
var _steam_puff_timer: float = 0.0
var _outro_step: int = 0
var _lamp_blink_cd: float = 0.0
var _lamp_blink_timer: float = 0.0
var _plow_unfolded: bool = false
var _popup_cd: float = 0.0

# 10 块 G+E 几何分件节点引用
var _collider: CollisionShape3D = null
var _visual_root: Node3D = null
var _body_pivot: Node3D = null
var _chassis_dome: MeshInstance3D = null
var _front_plow_pivot: Node3D = null
var _front_plow_mesh: MeshInstance3D = null
var _lid_root: Node3D = null
var _lid_porcelain: MeshInstance3D = null
var _lid_brass_band: MeshInstance3D = null
var _lid_cracks: Node3D = null
var _belly_core: MeshInstance3D = null
var _wheel_main_l: Node3D = null
var _wheel_main_r: Node3D = null
var _aux_wheel_l: Node3D = null
var _aux_wheel_r: Node3D = null
var _ear_l: Node3D = null
var _ear_r: Node3D = null
var _chimney: MeshInstance3D = null
var _chimney_glow_mat: StandardMaterial3D = null
var _flag_pivot: Node3D = null
var _flag_cloth: MeshInstance3D = null
var _flag_check_overlay: Node3D = null
var _flag_x_overlay: Node3D = null
var _headlight_mat: StandardMaterial3D = null
var _claw_l: Node3D = null
var _claw_r: Node3D = null
var _jump_marker: MeshInstance3D = null
var _chassis_mat: StandardMaterial3D = null
var _belly_mat: StandardMaterial3D = null
var _flag_mat: StandardMaterial3D = null
var _plow_mat: StandardMaterial3D = null
var _sys_font: SystemFont = null


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	axis_lock_linear_z = true
	_home_pos = global_position
	_init_font()
	_ensure_collider()
	_build_visual_rig()
	_apply_lid_visuals()
	_apply_flag_visuals()
	_update_lights_and_tints(0.0)


func set_player_ref(player: Node3D) -> void:
	_player_ref = player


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


func _ensure_collider() -> void:
	_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _collider == null:
		_collider = CollisionShape3D.new()
		_collider.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = Vector3(2.65, 1.80, 2.4)
		_collider.shape = box
		_collider.position = Vector3(0.0, 0.90, 0.0)
		add_child(_collider)


## 组装 exp-22 §4.1 的 10 块 G+E 几何分件（底部轮胎严格贴地 y=0.0，背盖顶 y≈1.82m）
func _build_visual_rig() -> void:
	if _visual_root != null:
		return
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_body_pivot.position = Vector3(0.0, 0.90, 0.0)
	_visual_root.add_child(_body_pivot)

	# 材质准备
	_chassis_mat = StandardMaterial3D.new()
	_chassis_mat.albedo_color = Color(0.72, 0.35, 0.20) # #B85A34 赤铜
	_chassis_mat.metallic = 0.55
	_chassis_mat.roughness = 0.42

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.85, 0.66, 0.31) # #D8A84E 暖黄铜
	brass_mat.metallic = 0.78
	brass_mat.roughness = 0.30

	var dark_brass_mat := StandardMaterial3D.new()
	dark_brass_mat.albedo_color = Color(0.74, 0.53, 0.20)
	dark_brass_mat.metallic = 0.85
	dark_brass_mat.roughness = 0.28

	_plow_mat = StandardMaterial3D.new()
	_plow_mat.albedo_color = Color(0.165, 0.184, 0.22) # #2A2F38 深锻铁前铲
	_plow_mat.metallic = 0.76
	_plow_mat.roughness = 0.38

	var porcelain_mat := StandardMaterial3D.new()
	porcelain_mat.albedo_color = Color(0.96, 0.937, 0.894) # #F5EFE4 乳白瓷盖
	porcelain_mat.roughness = 0.32

	_belly_mat = StandardMaterial3D.new()
	_belly_mat.albedo_color = Color(1.0, 0.72, 0.30) # #FFB84D 暖金橙软肚皮
	_belly_mat.emission_enabled = true
	_belly_mat.emission = Color(1.0, 0.66, 0.20)
	_belly_mat.emission_energy_multiplier = 0.8

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.42, 0.27, 0.16)
	wood_mat.roughness = 0.75

	_headlight_mat = StandardMaterial3D.new()
	_headlight_mat.albedo_color = Color(1.0, 0.96, 0.86)
	_headlight_mat.emission_enabled = true
	_headlight_mat.emission = Color(1.0, 0.94, 0.78)
	_headlight_mat.emission_energy_multiplier = 2.0

	_chimney_glow_mat = StandardMaterial3D.new()
	_chimney_glow_mat.albedo_color = Color(0.76, 0.56, 0.26)
	_chimney_glow_mat.metallic = 0.72
	_chimney_glow_mat.roughness = 0.35

	_flag_mat = StandardMaterial3D.new()
	_flag_mat.albedo_color = Color(0.95, 0.86, 0.47) # P1 淡黄 #F2DC78
	_flag_mat.roughness = 0.65

	# 1. ChassisDome：半球赤铜外壳 + 暖黄铜铆钉带
	_chassis_dome = MeshInstance3D.new()
	_chassis_dome.name = "ChassisDome"
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 1.25
	dome_mesh.height = 1.48
	dome_mesh.radial_segments = 24
	dome_mesh.rings = 10
	dome_mesh.is_hemisphere = true
	_chassis_dome.mesh = dome_mesh
	_chassis_dome.scale = Vector3(1.06, 1.0, 0.78)
	_chassis_dome.position = Vector3(0.0, -0.34, 0.0)
	_chassis_dome.set_surface_override_material(0, _chassis_mat)
	_body_pivot.add_child(_chassis_dome)

	var rivet_belt := MeshInstance3D.new()
	rivet_belt.name = "BrassRivetBelt"
	var belt_mesh := BoxMesh.new()
	belt_mesh.size = Vector3(2.62, 0.16, 1.92)
	rivet_belt.mesh = belt_mesh
	rivet_belt.position = Vector3(0.0, -0.32, 0.0)
	rivet_belt.set_surface_override_material(0, brass_mat)
	_body_pivot.add_child(rivet_belt)

	for rx in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		var stud := MeshInstance3D.new()
		var stud_mesh := SphereMesh.new()
		stud_mesh.radius = 0.055
		stud_mesh.height = 0.11
		stud.mesh = stud_mesh
		stud.position = Vector3(rx, -0.32, 0.98)
		stud.set_surface_override_material(0, dark_brass_mat)
		_body_pivot.add_child(stud)

	# 2. FrontPlowShield：深锻铁半圆厚铲（绕底部前缘铰链，谢幕摊平变金色跳坡！）
	_front_plow_pivot = Node3D.new()
	_front_plow_pivot.name = "FrontPlowShield"
	_front_plow_pivot.position = Vector3(1.22, -0.84, 0.0)
	_body_pivot.add_child(_front_plow_pivot)

	_front_plow_mesh = MeshInstance3D.new()
	var plow_box := BoxMesh.new()
	plow_box.size = Vector3(0.28, 1.24, 1.95)
	_front_plow_mesh.mesh = plow_box
	_front_plow_mesh.position = Vector3(0.14, 0.62, 0.0)
	_front_plow_mesh.rotation.z = deg_to_rad(-16.0)
	_front_plow_mesh.set_surface_override_material(0, _plow_mat)
	_front_plow_pivot.add_child(_front_plow_mesh)

	var plow_lip := MeshInstance3D.new()
	var lip_box := BoxMesh.new()
	lip_box.size = Vector3(0.46, 0.14, 2.02)
	plow_lip.mesh = lip_box
	plow_lip.position = Vector3(0.26, 0.06, 0.0)
	plow_lip.set_surface_override_material(0, brass_mat)
	_front_plow_pivot.add_child(plow_lip)

	# 3. BrassBandedLid：黄铜厚箍扣封瓷盖（核心护甲，耐久 2 → 1 崩箍露裂瓷 → 0 碎掀翻）
	_lid_root = Node3D.new()
	_lid_root.name = "BrassBandedLid"
	_lid_root.position = Vector3(-0.08, 0.56, 0.0)
	_body_pivot.add_child(_lid_root)

	_lid_porcelain = MeshInstance3D.new()
	var lid_cyl := CylinderMesh.new()
	lid_cyl.top_radius = 0.72
	lid_cyl.bottom_radius = 0.90
	lid_cyl.height = 0.36
	lid_cyl.radial_segments = 20
	_lid_porcelain.mesh = lid_cyl
	_lid_porcelain.scale = Vector3(1.0, 1.0, 0.90)
	_lid_porcelain.position = Vector3(0.0, 0.18, 0.0)
	_lid_porcelain.set_surface_override_material(0, porcelain_mat)
	_lid_root.add_child(_lid_porcelain)

	_lid_brass_band = MeshInstance3D.new()
	_lid_brass_band.name = "ThickBrassBand"
	var band_box := BoxMesh.new()
	band_box.size = Vector3(1.94, 0.24, 1.56)
	_lid_brass_band.mesh = band_box
	_lid_brass_band.position = Vector3(0.0, 0.14, 0.0)
	_lid_brass_band.set_surface_override_material(0, dark_brass_mat)
	_lid_root.add_child(_lid_brass_band)

	var strap := MeshInstance3D.new()
	var strap_box := BoxMesh.new()
	strap_box.size = Vector3(1.66, 0.16, 0.26)
	strap.mesh = strap_box
	strap.position = Vector3(0.0, 0.36, 0.0)
	strap.set_surface_override_material(0, dark_brass_mat)
	_lid_brass_band.add_child(strap)

	_lid_cracks = Node3D.new()
	_lid_cracks.name = "PorcelainCracks"
	_lid_cracks.visible = false
	var crack_mat := StandardMaterial3D.new()
	crack_mat.albedo_color = Color(0.18, 0.16, 0.14)
	for i in range(3):
		var cr := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.82, 0.05, 0.06)
		cr.mesh = cm
		cr.position = Vector3(-0.18 + i * 0.20, 0.37, 0.16 * (i - 1))
		cr.rotation.y = deg_to_rad(28.0 - i * 32.0)
		cr.set_surface_override_material(0, crack_mat)
		_lid_cracks.add_child(cr)
	_lid_root.add_child(_lid_cracks)

	# 4. BellyCore：底盘暖金橙软肚皮（翻肚皮时朝上呼吸发光）
	_belly_core = MeshInstance3D.new()
	_belly_core.name = "BellyCore"
	var belly_sph := SphereMesh.new()
	belly_sph.radius = 0.86
	belly_sph.height = 0.44
	_belly_core.mesh = belly_sph
	_belly_core.position = Vector3(0.0, -0.52, 0.0)
	_belly_core.set_surface_override_material(0, _belly_mat)
	_body_pivot.add_child(_belly_core)

	# 5. WheelMain_L/R + AuxWheel_L/R：2 大木辐铜边滚轮 + 2 辅助小轮
	_wheel_main_l = _create_wheel_node(0.46, 0.26, wood_mat, brass_mat)
	_wheel_main_l.name = "WheelMain_L"
	_wheel_main_l.position = Vector3(-0.62, -0.44, 0.88)
	_body_pivot.add_child(_wheel_main_l)

	_wheel_main_r = _create_wheel_node(0.46, 0.26, wood_mat, brass_mat)
	_wheel_main_r.name = "WheelMain_R"
	_wheel_main_r.position = Vector3(0.62, -0.44, 0.88)
	_body_pivot.add_child(_wheel_main_r)

	_aux_wheel_l = _create_wheel_node(0.24, 0.20, wood_mat, dark_brass_mat)
	_aux_wheel_l.name = "AuxWheel_L"
	_aux_wheel_l.position = Vector3(-1.08, -0.64, 0.68)
	_body_pivot.add_child(_aux_wheel_l)

	_aux_wheel_r = _create_wheel_node(0.24, 0.20, wood_mat, dark_brass_mat)
	_aux_wheel_r.name = "AuxWheel_R"
	_aux_wheel_r.position = Vector3(0.0, -0.64, -0.82)
	_body_pivot.add_child(_aux_wheel_r)

	# 6. BrassEars_L/R：P2 弹出“咔哒”砸锁底闸门
	_ear_l = _create_brass_ear(dark_brass_mat)
	_ear_l.name = "BrassEars_L"
	_ear_l.position = Vector3(-0.55, 0.30, -0.85)
	_body_pivot.add_child(_ear_l)

	_ear_r = _create_brass_ear(dark_brass_mat)
	_ear_r.name = "BrassEars_R"
	_ear_r.position = Vector3(-0.55, 0.30, 0.85)
	_body_pivot.add_child(_ear_r)

	# 7. SteamChimney：背侧短铜烟囱（喷火星铆钉弹）
	_chimney = MeshInstance3D.new()
	_chimney.name = "SteamChimney"
	var chim_cyl := CylinderMesh.new()
	chim_cyl.top_radius = 0.19
	chim_cyl.bottom_radius = 0.14
	chim_cyl.height = 0.62
	_chimney.mesh = chim_cyl
	_chimney.position = Vector3(-0.98, 0.66, 0.0)
	_chimney.rotation.z = deg_to_rad(14.0)
	_chimney.set_surface_override_material(0, _chimney_glow_mat)
	_body_pivot.add_child(_chimney)

	# 8. TailFlagPivot：尾旗高 2.65m（P1 淡黄 → P2 朱红 ✗ → 谢幕奶白格子合格旗）
	_flag_pivot = Node3D.new()
	_flag_pivot.name = "TailFlagPivot"
	_flag_pivot.position = Vector3(-1.26, -0.15, 0.0)
	_body_pivot.add_child(_flag_pivot)

	var mast := MeshInstance3D.new()
	var mast_cyl := CylinderMesh.new()
	mast_cyl.top_radius = 0.04
	mast_cyl.bottom_radius = 0.055
	mast_cyl.height = 1.92
	mast.mesh = mast_cyl
	mast.position = Vector3(0.0, 0.96, 0.0)
	mast.set_surface_override_material(0, brass_mat)
	_flag_pivot.add_child(mast)

	_flag_cloth = MeshInstance3D.new()
	var flag_box := BoxMesh.new()
	flag_box.size = Vector3(0.86, 0.50, 0.05)
	_flag_cloth.mesh = flag_box
	_flag_cloth.position = Vector3(-0.44, 1.66, 0.0)
	_flag_cloth.set_surface_override_material(0, _flag_mat)
	_flag_pivot.add_child(_flag_cloth)

	_flag_x_overlay = Node3D.new()
	_flag_x_overlay.position = Vector3(-0.44, 1.66, 0.04)
	var x_mat := StandardMaterial3D.new()
	x_mat.albedo_color = Color(0.98, 0.95, 0.88)
	for ang in [45.0, -45.0]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42, 0.08, 0.04)
		bar.mesh = bm
		bar.rotation.z = deg_to_rad(ang)
		bar.set_surface_override_material(0, x_mat)
		_flag_x_overlay.add_child(bar)
	_flag_pivot.add_child(_flag_x_overlay)

	_flag_check_overlay = Node3D.new()
	_flag_check_overlay.position = Vector3(-0.44, 1.66, 0.04)
	var check_mat := StandardMaterial3D.new()
	check_mat.albedo_color = Color(0.14, 0.17, 0.22)
	for cx in [-0.28, 0.0, 0.28]:
		for cy in [-0.12, 0.12]:
			if ((int(roundf((cx + 0.28) / 0.28)) + int(roundf((cy + 0.12) / 0.24))) % 2) == 0:
				var sq := MeshInstance3D.new()
				var sm := BoxMesh.new()
				sm.size = Vector3(0.26, 0.22, 0.04)
				sq.mesh = sm
				sq.position = Vector3(cx, cy, 0.0)
				sq.set_surface_override_material(0, check_mat)
				_flag_check_overlay.add_child(sq)
	_flag_pivot.add_child(_flag_check_overlay)

	# 9. HeadlightEye：车灯（待机暖白 / 冲刺耀金 / 晕眩微蓝）
	var lamp := MeshInstance3D.new()
	lamp.name = "HeadlightEye"
	var lamp_sph := SphereMesh.new()
	lamp_sph.radius = 0.21
	lamp_sph.height = 0.42
	lamp.mesh = lamp_sph
	lamp.position = Vector3(1.10, 0.16, 0.22)
	lamp.set_surface_override_material(0, _headlight_mat)
	_body_pivot.add_child(lamp)

	# 10. TinyMeasuringClaws_L/R：测量小铜爪（待机蹭线探距、翻肚皮慌张乱扒拉！）
	_claw_l = _create_tiny_claw(brass_mat)
	_claw_l.name = "TinyMeasuringClaws_L"
	_claw_l.position = Vector3(0.95, -0.58, 0.80)
	_body_pivot.add_child(_claw_l)

	_claw_r = _create_tiny_claw(brass_mat)
	_claw_r.name = "TinyMeasuringClaws_R"
	_claw_r.position = Vector3(0.95, -0.58, -0.80)
	_body_pivot.add_child(_claw_r)

	# 落地提示标线（高跳砸地前显示，帮助玩家预判）
	_jump_marker = MeshInstance3D.new()
	_jump_marker.name = "JumpLandingMarker"
	_jump_marker.top_level = true
	var m_box := BoxMesh.new()
	m_box.size = Vector3(3.0, 0.08, 2.2)
	_jump_marker.mesh = m_box
	var m_mat := StandardMaterial3D.new()
	m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_mat.albedo_color = Color(1.0, 0.78, 0.22, 0.58)
	_jump_marker.set_surface_override_material(0, m_mat)
	_jump_marker.visible = false
	add_child(_jump_marker)


func _create_wheel_node(radius: float, thickness: float, wood_mat: Material, rim_mat: Material) -> Node3D:
	var n := Node3D.new()
	var rim := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = thickness
	cyl.radial_segments = 16
	rim.mesh = cyl
	rim.rotation.x = deg_to_rad(90.0)
	rim.set_surface_override_material(0, rim_mat)
	n.add_child(rim)

	var spoke_box := BoxMesh.new()
	spoke_box.size = Vector3(radius * 1.7, radius * 0.28, thickness + 0.04)
	for ang in [0.0, 90.0]:
		var sp := MeshInstance3D.new()
		sp.mesh = spoke_box
		sp.rotation.z = deg_to_rad(ang)
		sp.set_surface_override_material(0, wood_mat)
		n.add_child(sp)
	return n


func _create_brass_ear(mat: Material) -> Node3D:
	var ear := Node3D.new()
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.46, 0.58, 0.14)
	plate.mesh = box
	plate.position = Vector3(0.0, 0.22, 0.0)
	plate.set_surface_override_material(0, mat)
	ear.add_child(plate)
	return ear


func _create_tiny_claw(mat: Material) -> Node3D:
	var claw := Node3D.new()
	var arm := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.46, 0.10, 0.10)
	arm.mesh = bm
	arm.position = Vector3(0.20, 0.0, 0.0)
	arm.set_surface_override_material(0, mat)
	claw.add_child(arm)
	var tip := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.14, 0.22, 0.10)
	tip.mesh = tm
	tip.position = Vector3(0.42, -0.09, 0.0)
	tip.set_surface_override_material(0, mat)
	claw.add_child(tip)
	return claw


## 鸭子类型契约方法
func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, 0.92, 0.0)


func get_hit_half_extents() -> Vector2:
	if state == BossState.FLIPPED or state == BossState.FLIP_TAIL_WINDOW:
		return Vector2(1.40, 0.85)
	return Vector2(1.42, 0.94)


func allows_safe_bounce() -> bool:
	return not is_defeated


func get_heavy_impact_response() -> Dictionary:
	return _last_heavy_response


func get_rejected_heavy_bounce_vy() -> float:
	var vy: float = _rejected_heavy_bounce_vy
	_rejected_heavy_bounce_vy = 0.0
	return vy


func get_state_label() -> String:
	match state:
		BossState.DORMANT: return "待机测线"
		BossState.INTRO: return "鸣哨入场"
		BossState.SLOW_ROLL: return "测量慢滚"
		BossState.DASH_TELEGRAPH: return "叮铃蓄冲！"
		BossState.DASH_CHARGE: return "叮铃冲刺！"
		BossState.DASH_SLIDE_CRASH: return "失控撞墙！"
		BossState.RIVET_TELEGRAPH: return "烟囱蓄火"
		BossState.RIVET_FIRE: return "发射火星弹"
		BossState.JUMP_TELEGRAPH: return "高跳蓄汽"
		BossState.JUMP_AIR: return "高空下砸！"
		BossState.JUMP_RECOVERY: return "砸地喘息"
		BossState.EAR_LOCK_TELEGRAPH: return "防撞耳锁墙！"
		BossState.STUN_BRIEF: return "短暂震慑"
		BossState.FLIPPED: return "四脚朝天（快用 B/F 重砸！）"
		BossState.FLIP_TAIL_WINDOW: return "尾窗补刀（快用 X/J！）"
		BossState.GET_UP_INVULN: return "翻身换盖"
		BossState.PHASE_TRANSITION: return "P2 暴走换旗！"
		BossState.VICTORY_OUTRO: return "试航合格退场"
		BossState.DEFEATED: return "试航通过"
	return ""


## 唤醒战斗（进入 WakeTrigger 调用）
func wake_up(fast_retry: bool = false) -> void:
	if permanently_defeated or is_defeated or state != BossState.DORMANT:
		return
	retry_fast_mode = fast_retry
	_face_player()
	if fast_retry:
		_enter_state(BossState.SLOW_ROLL, 1.2)
		boss_feedback.emit("铆钉滚筒兽：秒开重打！", Color(0.98, 0.78, 0.34))
	else:
		_enter_state(BossState.INTRO, 2.0)
		if audio_chime != null:
			audio_chime.play_beetle_steam_chug()
		boss_feedback.emit("赤铜试航员「铆钉滚筒兽」启动！试试橙墙弹球或 LB 弹反！", Color(0.98, 0.80, 0.34))


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_popup_cd = maxf(0.0, _popup_cd - delta)
	_lamp_blink_cd = maxf(0.0, _lamp_blink_cd - delta)
	_lamp_blink_timer = maxf(0.0, _lamp_blink_timer - delta)

	if _jump_marker != null:
		_jump_marker.visible = (state == BossState.JUMP_TELEGRAPH or state == BossState.JUMP_AIR)
		if _jump_marker.visible:
			_jump_marker.global_position = Vector3(_jump_target_x, 0.05, 0.0)

	match state:
		BossState.DORMANT:
			_process_dormant(delta)
		BossState.INTRO:
			_process_intro(delta)
		BossState.SLOW_ROLL:
			_process_slow_roll(delta)
		BossState.DASH_TELEGRAPH:
			_process_dash_telegraph(delta)
		BossState.DASH_CHARGE:
			_process_dash_charge(delta)
		BossState.DASH_SLIDE_CRASH:
			_process_dash_slide_crash(delta)
		BossState.RIVET_TELEGRAPH:
			_process_rivet_telegraph(delta)
		BossState.RIVET_FIRE:
			_process_rivet_fire(delta)
		BossState.JUMP_TELEGRAPH:
			_process_jump_telegraph(delta)
		BossState.JUMP_AIR:
			_process_jump_air(delta)
		BossState.JUMP_RECOVERY:
			_process_jump_recovery(delta)
		BossState.EAR_LOCK_TELEGRAPH:
			_process_ear_lock_telegraph(delta)
		BossState.STUN_BRIEF:
			_process_stun_brief(delta)
		BossState.FLIPPED:
			_process_flipped(delta)
		BossState.FLIP_TAIL_WINDOW:
			_process_flip_tail_window(delta)
		BossState.GET_UP_INVULN:
			_process_get_up_invuln(delta)
		BossState.PHASE_TRANSITION:
			_process_phase_transition(delta)
		BossState.VICTORY_OUTRO:
			_process_victory_outro(delta)
		BossState.DEFEATED:
			_process_defeated_idle(delta)

	_update_visual_animations(delta)
	_update_lights_and_tints(delta)
	global_position.z = 0.0


func _enter_state(next: BossState, timer: float = 0.0) -> void:
	state = next
	_state_timer = timer
	is_telegraphing = false
	is_parryable = false
	if next == BossState.FLIPPED or next == BossState.FLIP_TAIL_WINDOW or next == BossState.STUN_BRIEF:
		stun_timer = maxf(stun_timer, timer)
	else:
		stun_timer = 0.0


func _process_dormant(delta: float) -> void:
	# 性格小动作：待机拿铁铲轻轻蹭黄铜标线探距
	global_position.x = lerpf(global_position.x, _home_pos.x + sin(_anim_time * 1.4) * 0.25, minf(1.0, delta * 3.0))
	global_position.y = 0.0
	_steam_puff_timer -= delta
	if _steam_puff_timer <= 0.0:
		_steam_puff_timer = 2.6
		_spawn_steam_puff()


func _process_intro(delta: float) -> void:
	_state_timer -= delta
	global_position.y = 0.0
	_steam_puff_timer -= delta
	if _steam_puff_timer <= 0.0:
		_steam_puff_timer = 0.65
		_spawn_steam_puff()
	if _state_timer <= 0.0:
		_enter_state(BossState.SLOW_ROLL, 1.5)


func _process_slow_roll(delta: float) -> void:
	global_position.y = 0.0
	if _roll_pause_timer > 0.0:
		_roll_pause_timer -= delta
		return
	var roll_speed: float = 3.2 if phase == 1 else 4.2
	global_position.x += _roll_dir * roll_speed * delta
	if global_position.x <= ACTIVE_MIN_X:
		global_position.x = ACTIVE_MIN_X
		_roll_dir = 1.0
		_roll_pause_timer = 0.50
	elif global_position.x >= ACTIVE_MAX_X:
		global_position.x = ACTIVE_MAX_X
		_roll_dir = -1.0
		_roll_pause_timer = 0.50
	_facing = _roll_dir
	_state_timer -= delta
	if _state_timer <= 0.0:
		_pick_next_attack()


func _pick_next_attack() -> void:
	_face_player()
	if phase == 1:
		match _next_action_index % 4:
			0:
				_start_dash_telegraph()
			1:
				_start_rivet_telegraph()
			2:
				_start_dash_telegraph()
			3:
				_start_jump_telegraph()
	else:
		match _next_action_index % 4:
			0:
				_start_ear_lock_telegraph()
			1:
				_start_rivet_telegraph()
			2:
				_start_dash_telegraph()
			3:
				_start_jump_telegraph()
	_next_action_index += 1


func _start_dash_telegraph() -> void:
	_face_player()
	var dur: float = 0.75 if phase == 1 else 0.55
	_enter_state(BossState.DASH_TELEGRAPH, dur)
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()
		audio_chime.play_beetle_steam_chug()
	_spawn_steam_puff()


func _process_dash_telegraph(delta: float) -> void:
	_state_timer -= delta
	# 蓄冲最后 0.25s 提前开放弹反窗，手感更友好
	is_parryable = _state_timer <= 0.25
	is_telegraphing = is_parryable
	if _state_timer <= 0.0:
		_enter_state(BossState.DASH_CHARGE, 0.90)
		is_parryable = true
		_dash_travel_left = 6.2


func _process_dash_charge(delta: float) -> void:
	var spd: float = 11.5 if phase == 1 else 14.0
	var step: float = spd * delta
	global_position.x = clampf(global_position.x + _facing * step, -WALL_CRASH_X, WALL_CRASH_X)
	global_position.y = 0.0
	_dash_travel_left -= step
	_state_timer -= delta
	is_parryable = true
	if _dash_travel_left <= 0.0 or _state_timer <= 0.0 or absf(global_position.x) >= WALL_CRASH_X - 0.05:
		is_parryable = false
		_roll_pause_timer = 0.45
		_roll_dir = -signf(global_position.x) if absf(global_position.x) > 3.2 else _facing
		_enter_state(BossState.SLOW_ROLL, 0.85)


func _process_dash_slide_crash(delta: float) -> void:
	# ★ 高光 1：被 LB 弹反后失控高速滑撞最近底橙墙！若 P2 该侧锁底闸升起，当场震开铁闸并翻肚皮！
	global_position.x += _crash_dir * 19.0 * delta
	global_position.y = 0.0
	var hit_left: bool = _crash_dir < 0.0 and global_position.x <= -WALL_CRASH_X
	var hit_right: bool = _crash_dir > 0.0 and global_position.x >= WALL_CRASH_X
	if hit_left or hit_right:
		var side: int = -1 if hit_left else 1
		global_position.x = clampf(global_position.x, -WALL_CRASH_X, WALL_CRASH_X)
		if side < 0 and shutters_active_l:
			shutters_active_l = false
			shutter_slammed_open.emit(-1)
			boss_feedback.emit("震开左铁闸！", Color(1.0, 0.86, 0.30))
		elif side > 0 and shutters_active_r:
			shutters_active_r = false
			shutter_slammed_open.emit(1)
			boss_feedback.emit("震开右铁闸！", Color(1.0, 0.86, 0.30))
		if audio_chime != null:
			audio_chime.play_iron_clang()
			audio_chime.play_porcelain_shatter()
		camera_shake_requested.emit(0.45, 0.28)
		hitstop_requested.emit(0.07)
		_spawn_porcelain_shards()
		_spawn_impact_burst(global_position + Vector3(_crash_dir * 1.1, 1.0, 0.2), Color(1.0, 0.78, 0.26), 10)
		lid_hp = 0
		lid_changed.emit(lid_hp, LID_MAX_HP)
		_apply_core_damage(3)
		if not is_defeated and state != BossState.PHASE_TRANSITION:
			_enter_flipped(0.0, "失控撞墙翻肚皮！-3 核伤！快用 B/F 铁球重砸！")


func _start_rivet_telegraph() -> void:
	_face_player()
	_enter_state(BossState.RIVET_TELEGRAPH, 0.70)
	_rivets_left_to_fire = 1 if phase == 1 else 2
	_rivet_gap_timer = 0.0
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
	_spawn_steam_puff()


func _process_rivet_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.RIVET_FIRE, 0.60)
		_fire_rivet_projectile()
		_rivets_left_to_fire -= 1
		_rivet_gap_timer = 0.55


func _process_rivet_fire(delta: float) -> void:
	if _rivets_left_to_fire > 0:
		_rivet_gap_timer -= delta
		if _rivet_gap_timer <= 0.0:
			_face_player()
			_fire_rivet_projectile()
			_rivets_left_to_fire -= 1
			_rivet_gap_timer = 0.55
		return
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.SLOW_ROLL, 1.3)


func _fire_rivet_projectile() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := EnemyProjectile.new()
	proj.name = "BossRivetSpark"
	proj.owner_enemy = self
	proj.can_swallow = true # D-60 高光 2：允许吞弹 360° 反吐秒破背盖！
	proj.velocity = Vector3(_facing * 6.4, 0.0, 0.0)

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.30
	col.shape = sph
	proj.add_child(col)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var mesh := SphereMesh.new()
	mesh.radius = 0.30
	mesh.height = 0.60
	orb.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.52, 0.18)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.14)
	mat.emission_energy_multiplier = 2.6
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	proj.global_position = Vector3(global_position.x + _facing * 1.1, 1.45, 0.0)
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
	_spawn_steam_puff()


func _start_jump_telegraph() -> void:
	# 优先落在厅中心附近，让左右贴地金波有充足反应空间
	var target_x: float = 0.0
	if _player_ref != null and is_instance_valid(_player_ref):
		target_x = clampf(_player_ref.global_position.x * 0.4, -3.5, 3.5)
	_jump_target_x = target_x
	_enter_state(BossState.JUMP_TELEGRAPH, 0.80)
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()


func _process_jump_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.JUMP_AIR, 3.0)
		_jump_phase = 0
		_jump_vy = 13.8
		_jump_hang_timer = 0.20


func _process_jump_air(delta: float) -> void:
	if _jump_phase == 0:
		global_position.x = lerpf(global_position.x, _jump_target_x, minf(1.0, delta * 4.5))
		global_position.y += _jump_vy * delta
		_jump_vy -= 26.0 * delta
		if global_position.y >= 4.2 or _jump_vy <= 0.0:
			global_position.y = minf(4.2, global_position.y)
			_jump_phase = 1
	elif _jump_phase == 1:
		_jump_hang_timer -= delta
		if _jump_hang_timer <= 0.0:
			_jump_phase = 2
			_jump_vy = -18.5
	else:
		global_position.y += _jump_vy * delta
		_jump_vy -= 28.0 * delta
		if global_position.y <= 0.0:
			global_position.y = 0.0
			_spawn_ground_waves()
			if audio_chime != null:
				audio_chime.play_beetle_ear_slam()
			camera_shake_requested.emit(0.35, 0.22)
			_enter_state(BossState.JUMP_RECOVERY, 1.50)


func _spawn_ground_waves() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	for dir_x in [-1.0, 1.0]:
		var wave := BossGroundWave.new()
		wave.name = "BossGroundWave"
		parent_node.add_child(wave)
		wave.global_position = Vector3(global_position.x + dir_x * 1.15, 0.0, 0.0)
		wave.setup_wave(dir_x, 8.5, self, -10.2, 10.2)


func _process_jump_recovery(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.SLOW_ROLL, 1.1)


func _start_ear_lock_telegraph() -> void:
	_enter_state(BossState.EAR_LOCK_TELEGRAPH, 0.65)
	if audio_chime != null:
		audio_chime.play_beetle_ear_slam()
	boss_feedback.emit("防撞耳砸锁底闸！抬头走斜角橙墙，或 LB 弹反冲刺撞开闸门！", Color(1.0, 0.62, 0.24))


func _process_ear_lock_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		shutters_requested.emit(true, 2.2)
		_start_dash_telegraph()


func _process_stun_brief(delta: float) -> void:
	_state_timer -= delta
	stun_timer = maxf(0.0, _state_timer)
	if _state_timer <= 0.0:
		_enter_state(BossState.SLOW_ROLL, 1.2)


func _enter_flipped(bonus_sec: float, msg: String) -> void:
	_belly_heavy_slam_used = false
	_flip_bonus_sec = bonus_sec
	var dur: float = (3.0 if phase == 1 else 2.6) + bonus_sec
	_enter_state(BossState.FLIPPED, dur)
	stun_timer = dur
	lid_hp = 0
	lid_changed.emit(lid_hp, LID_MAX_HP)
	_apply_lid_visuals()
	global_position.y = 0.0
	if msg != "":
		boss_feedback.emit(msg, Color(1.0, 0.88, 0.30))


func _process_flipped(delta: float) -> void:
	_state_timer -= delta
	stun_timer = maxf(0.0, _state_timer)
	global_position.y = 0.0
	if _state_timer <= 0.0:
		_enter_state(BossState.GET_UP_INVULN, GET_UP_INVULN_SEC)
		lid_hp = LID_MAX_HP
		lid_changed.emit(lid_hp, LID_MAX_HP)
		_apply_lid_visuals()


func _process_flip_tail_window(delta: float) -> void:
	# Critic R2：吃满 1 次 B/F 重砸后仅给 0.45s X/J 补刀尾窗，到点立刻翻身起立
	_state_timer -= delta
	stun_timer = maxf(0.0, _state_timer)
	global_position.y = 0.0
	if _state_timer <= 0.0:
		_enter_state(BossState.GET_UP_INVULN, GET_UP_INVULN_SEC)
		lid_hp = LID_MAX_HP
		lid_changed.emit(lid_hp, LID_MAX_HP)
		_apply_lid_visuals()


func _process_get_up_invuln(delta: float) -> void:
	_state_timer -= delta
	global_position.y = 0.0
	if _state_timer <= 0.0:
		_enter_state(BossState.SLOW_ROLL, 1.4)


func _start_phase_transition() -> void:
	phase = 2
	lid_hp = LID_MAX_HP
	_flip_bonus_sec = 0.0
	_belly_heavy_slam_used = false
	var dur: float = 0.60 if retry_fast_mode else 1.80
	_enter_state(BossState.PHASE_TRANSITION, dur)
	_apply_lid_visuals()
	_apply_flag_visuals()
	if audio_chime != null:
		audio_chime.play_beetle_ear_slam()
	camera_shake_requested.emit(0.42, 0.30)
	_spawn_impact_burst(global_position + Vector3(0.0, 1.2, 0.25), Color(1.0, 0.48, 0.22), 14)
	shutters_requested.emit(true, 1.1)
	phase_changed.emit(phase)
	boss_feedback.emit("二阶段暴走！尾旗翻朱红 ✗ · 防撞耳激活！", Color(1.0, 0.46, 0.24))


func _process_phase_transition(delta: float) -> void:
	_state_timer -= delta
	global_position.y = 0.0
	if _state_timer <= 0.0:
		_next_action_index = 0
		_enter_state(BossState.SLOW_ROLL, 0.9)


func _start_victory_outro() -> void:
	is_defeated = true
	permanently_defeated = true
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	shutters_requested.emit(false, 0.0)
	if _collider != null:
		_collider.set_deferred("disabled", true)
	_outro_step = 0
	_enter_state(BossState.VICTORY_OUTRO, 3.8)
	_apply_flag_visuals()
	defeated_outro_started.emit()
	boss_feedback.emit("试航通过！铆钉滚筒兽正在摊开铁铲变成永久跳坡…", Color(0.98, 0.92, 0.62))


func _process_victory_outro(delta: float) -> void:
	_state_timer -= delta
	global_position.y = 0.0
	_facing = 1.0
	global_position.x = lerpf(global_position.x, VICTORY_PARK_X, minf(1.0, delta * 2.2))
	if _outro_step == 0 and (_state_timer <= 2.4 or absf(global_position.x - VICTORY_PARK_X) < 0.25):
		_outro_step = 1
		_plow_unfolded = true
		if audio_chime != null:
			audio_chime.play_beetle_pass_sigh()
		_spawn_steam_puff()
		victory_ramp_ready.emit()
		boss_feedback.emit("右出口闸门已降下！踩着铁铲斜坡走去右阳台拿奖品吧！", Color(1.0, 0.90, 0.42))
	if _state_timer <= 0.0:
		global_position.x = VICTORY_PARK_X
		_plow_unfolded = true
		if _outro_step < 1:
			_outro_step = 1
			victory_ramp_ready.emit()
		_enter_state(BossState.DEFEATED, 0.0)


func _process_defeated_idle(_delta: float) -> void:
	global_position.x = VICTORY_PARK_X
	global_position.y = 0.0
	# 性格小动作：eevo 走近时暖白车灯低低闪亮两次
	if _player_ref != null and is_instance_valid(_player_ref) and _lamp_blink_cd <= 0.0:
		if _player_ref.global_position.distance_to(global_position) <= 5.2:
			_lamp_blink_cd = 4.2
			_lamp_blink_timer = 0.75


## ★ 高光 1：被主角 LB 精准弹反回调
func on_parried(player_pos: Vector3) -> void:
	if is_defeated or state in [BossState.DORMANT, BossState.INTRO, BossState.PHASE_TRANSITION, BossState.VICTORY_OUTRO, BossState.DEFEATED, BossState.GET_UP_INVULN]:
		return
	if state == BossState.DASH_CHARGE or (state == BossState.DASH_TELEGRAPH and is_parryable):
		# 失控滑撞最近底橙墙（若在中央则顺冲刺方向撞）
		if absf(global_position.x) > 0.6:
			_crash_dir = -1.0 if global_position.x < 0.0 else 1.0
		else:
			_crash_dir = _facing
		if absf(_crash_dir) < 0.1:
			_crash_dir = -1.0 if player_pos.x >= global_position.x else 1.0
		_enter_state(BossState.DASH_SLIDE_CRASH, 1.5)
		boss_feedback.emit("叮！弹反叮铃冲刺！失控撞墙去吧！", Color(1.0, 0.90, 0.30))
	elif state != BossState.FLIPPED and state != BossState.FLIP_TAIL_WINDOW:
		# D-14：普通弹反 Boss 仅短暂震慑 0.75s（绝不白送 2.5s 傻站！）
		_enter_state(BossState.STUN_BRIEF, BRIEF_PARRY_STUN_SEC)
		boss_feedback.emit("精准弹反！（Boss 短暂震慑 0.75s）", Color(1.0, 0.88, 0.30))


## D-14 + R2：绝不允许 LT 大招等调用覆盖翻肚皮计时！
func apply_stun(duration: float = BRIEF_PARRY_STUN_SEC, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	if state in [
		BossState.DORMANT,
		BossState.INTRO,
		BossState.PHASE_TRANSITION,
		BossState.FLIPPED,
		BossState.FLIP_TAIL_WINDOW,
		BossState.GET_UP_INVULN,
		BossState.VICTORY_OUTRO,
		BossState.DEFEATED,
		BossState.DASH_SLIDE_CRASH,
	]:
		return
	var clamped: float = minf(duration, BRIEF_PARRY_STUN_SEC)
	_enter_state(BossState.STUN_BRIEF, clamped)


## 显式 hit_source 结算伤害/护甲（末尾可选第 5 参数，兼容 1~5 参数调用！）
func take_damage(_amount: int = 1, hit_dir: Vector3 = Vector3.ZERO, _cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	_last_heavy_response = {"preserve_vx": false, "bounce_vy": -1.0, "grant_overcharge": true}
	_rejected_heavy_bounce_vy = 0.0
	if is_defeated or state in [
		BossState.DORMANT,
		BossState.INTRO,
		BossState.PHASE_TRANSITION,
		BossState.GET_UP_INVULN,
		BossState.VICTORY_OUTRO,
		BossState.DEFEATED,
		BossState.DASH_SLIDE_CRASH,
	]:
		return false

	var src: StringName = hit_source
	if src == &"":
		src = &"whip" if _amount <= 1 else &"iron_ball"

	var is_heavy_ball: bool = src in [&"iron_ball", &"orange_bounce", &"orange_parry_boost"]
	var is_ult: bool = src in [&"ultimate_shockwave", &"ultimate_cannon", &"ultimate_meteor"]
	var is_light: bool = src in [&"whip", &"stomp", &"dash"]

	# 1. 翻肚皮 / 尾窗补刀状态
	if state == BossState.FLIPPED or state == BossState.FLIP_TAIL_WINDOW:
		if is_heavy_ball:
			if state == BossState.FLIP_TAIL_WINDOW or _belly_heavy_slam_used:
				_rejected_heavy_bounce_vy = 8.5
				return false
			_belly_heavy_slam_used = true
			_last_heavy_response = {
				"preserve_vx": true,
				"bounce_vy": FLIP_BELLY_BOUNCE_VY,
				"grant_overcharge": true,
			}
			_hurt_flash_timer = 0.22
			_apply_core_damage(FLIP_BELLY_HEAVY_DAMAGE)
			_spawn_impact_burst(get_hit_center(), Color(1.0, 0.86, 0.24), 12)
			if not is_defeated and state == BossState.FLIPPED:
				_enter_state(BossState.FLIP_TAIL_WINDOW, FLIP_TAIL_WINDOW_SEC)
				boss_feedback.emit("翻肚皮重砸！-6 HP +1 爆槽！0.45s 内快用 X/J 补刀！", Color(1.0, 0.88, 0.28))
			return true
		if is_light:
			if not ignore_cooldown and _hit_cooldown > 0.0:
				return false
			_hit_cooldown = 0.16
			_hurt_flash_timer = 0.14
			_apply_core_damage(1)
			_spawn_impact_burst(get_hit_center(), Color(1.0, 0.72, 0.34), 5)
			return true
		if src == &"swallow_shot":
			_hurt_flash_timer = 0.20
			_apply_core_damage(4)
			_spawn_impact_burst(get_hit_center(), Color(0.54, 0.98, 0.92), 10)
			return true
		if is_ult:
			_hurt_flash_timer = 0.22
			_apply_core_damage(6)
			_spawn_impact_burst(get_hit_center(), Color(1.0, 0.88, 0.28), 12)
			return true
		return false

	# 2. 完整 / 裂瓷铜箍盖护甲判定
	var hit_zone: StringName = _classify_hit_zone(hit_dir, src)
	if hit_zone == &"plow" and not is_ult:
		if audio_chime != null:
			audio_chime.play_iron_clang()
		_spawn_impact_burst(global_position + Vector3(_facing * 1.35, 0.65, 0.2), Color(1.0, 0.84, 0.42), 5)
		_spawn_popup_text("铁铲太厚！弹墙绕背！", Color(0.95, 0.82, 0.56))
		if is_heavy_ball:
			_rejected_heavy_bounce_vy = 8.0
		return false

	if is_light:
		if audio_chime != null:
			audio_chime.play_iron_clang()
		_spawn_impact_burst(global_position + Vector3(0.0, 1.65, 0.25), Color(1.0, 0.88, 0.52), 5)
		if src == &"whip":
			_spawn_popup_text("太硬！用铁球/反吐", Color(1.0, 0.82, 0.38))
			boss_feedback.emit("背壳太硬！用铁球/反吐", Color(1.0, 0.80, 0.34))
		return false

	if src == &"swallow_shot":
		# ★ 高光 2：D-60 反吐无视黄铜厚箍，1 击必碎掀翻 + 3 核伤！
		if audio_chime != null:
			audio_chime.play_brass_band_snap()
			audio_chime.play_porcelain_shatter()
		_spawn_brass_band_flyoff()
		_spawn_porcelain_shards()
		camera_shake_requested.emit(0.40, 0.24)
		hitstop_requested.emit(0.07)
		lid_hp = 0
		lid_changed.emit(lid_hp, LID_MAX_HP)
		_apply_core_damage(3)
		if not is_defeated and state != BossState.PHASE_TRANSITION:
			_enter_flipped(0.0, "吞弹反吐破盖！-3 核伤！快用 B/F 重砸！")
		return true

	if is_ult:
		if audio_chime != null:
			audio_chime.play_porcelain_shatter()
		_spawn_porcelain_shards()
		camera_shake_requested.emit(0.42, 0.26)
		lid_hp = 0
		lid_changed.emit(lid_hp, LID_MAX_HP)
		_apply_core_damage(4)
		if not is_defeated and state != BossState.PHASE_TRANSITION:
			_enter_flipped(0.0, "爆槽大招轰开瓷盖！-4 核伤！")
		return true

	if is_heavy_ball:
		if not ignore_cooldown and _hit_cooldown > 0.0:
			return false
		_hit_cooldown = 0.22
		_hurt_flash_timer = 0.16
		var armor_dmg: int = 1
		var core_on_break: int = 2
		var flip_bonus: float = 0.0
		var bounce_vy: float = 10.2
		if src == &"orange_parry_boost":
			armor_dmg = 2
			core_on_break = 4
			flip_bonus = 0.60
			bounce_vy = 11.2
		elif src == &"orange_bounce":
			armor_dmg = 1
			core_on_break = 2
			bounce_vy = 10.5
		elif src == &"iron_ball":
			# 高空落下 vy <= -11 直接扣 2 点破盖
			var falling_fast: bool = hit_dir.y <= -11.0
			if not falling_fast and _player_ref != null and is_instance_valid(_player_ref) and _player_ref is CharacterBody3D:
				falling_fast = (_player_ref as CharacterBody3D).velocity.y <= -11.0
			if falling_fast:
				armor_dmg = 2
		_last_heavy_response = {
			"preserve_vx": true,
			"bounce_vy": bounce_vy,
			"grant_overcharge": false,
		}
		var prev_lid: int = lid_hp
		lid_hp = maxi(0, lid_hp - armor_dmg)
		lid_changed.emit(lid_hp, LID_MAX_HP)
		_apply_lid_visuals()
		if lid_hp <= 0:
			if audio_chime != null:
				audio_chime.play_porcelain_shatter()
			if prev_lid == 2:
				_spawn_brass_band_flyoff()
			_spawn_porcelain_shards()
			camera_shake_requested.emit(0.38, 0.24)
			hitstop_requested.emit(0.07)
			_apply_core_damage(core_on_break)
			if not is_defeated and state != BossState.PHASE_TRANSITION:
				var tip: String = "超速橙弹秒破背盖！-%d 核伤（翻身 +0.6s！）" % core_on_break if src == &"orange_parry_boost" else "瓷盖炸裂翻肚皮！-%d 核伤！快砸肚皮！" % core_on_break
				_enter_flipped(flip_bonus, tip)
		else:
			if audio_chime != null:
				audio_chime.play_brass_band_snap()
			_spawn_brass_band_flyoff()
			camera_shake_requested.emit(0.24, 0.16)
			hitstop_requested.emit(0.045)
			_spawn_popup_text("铜箍崩断！再来一击破瓷！", Color(1.0, 0.88, 0.36))
			boss_feedback.emit("铜箍崩断露裂瓷！再砸一下掀翻！", Color(1.0, 0.86, 0.34))
		return true

	return false


func _classify_hit_zone(hit_dir: Vector3, src: StringName) -> StringName:
	if src in [&"ultimate_shockwave", &"ultimate_cannon", &"ultimate_meteor", &"orange_parry_boost"]:
		return &"lid"
	if _player_ref != null and is_instance_valid(_player_ref):
		var dx: float = _player_ref.global_position.x - global_position.x
		var on_front_side: bool = (dx * _facing) > 0.72
		if on_front_side and _player_ref.global_position.y < 1.02 and absf(hit_dir.y) < 0.32 and src != &"orange_bounce":
			return &"plow"
	return &"lid"


func _apply_core_damage(dmg: int) -> void:
	if is_defeated or dmg <= 0:
		return
	if phase == 1 and hp - dmg <= PHASE_2_THRESHOLD:
		hp = PHASE_2_THRESHOLD
		hp_changed.emit(hp, max_hp, phase)
		_start_phase_transition()
		return
	hp = maxi(0, hp - dmg)
	hp_changed.emit(hp, max_hp, phase)
	if hp <= 0:
		_start_victory_outro()


## 存档钟 / 逃跑脱战调用：若已永久击败则绝对跳过复活！
func reset_enemy() -> void:
	if permanently_defeated:
		return
	_restore_combat_fresh(false)


## 按 R 显式完全重打（绕过 permanently_defeated）
func force_retry_reset() -> void:
	permanently_defeated = false
	_restore_combat_fresh(true)


func _restore_combat_fresh(fast_retry: bool) -> void:
	is_defeated = false
	retry_fast_mode = fast_retry
	hp = MAX_HP
	lid_hp = LID_MAX_HP
	phase = 1
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	_belly_heavy_slam_used = false
	_flip_bonus_sec = 0.0
	_next_action_index = 0
	_plow_unfolded = false
	_outro_step = 0
	_facing = -1.0
	_roll_dir = -1.0
	_roll_pause_timer = 0.0
	shutters_active_l = false
	shutters_active_r = false
	global_position = _home_pos
	velocity = Vector3.ZERO
	if _collider != null:
		_collider.set_deferred("disabled", false)
	if _body_pivot != null:
		_body_pivot.rotation = Vector3.ZERO
	_enter_state(BossState.DORMANT, 0.0)
	_apply_lid_visuals()
	_apply_flag_visuals()
	hp_changed.emit(hp, max_hp, phase)
	lid_changed.emit(lid_hp, LID_MAX_HP)
	phase_changed.emit(phase)


func _face_player() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0


func _apply_lid_visuals() -> void:
	if _lid_root != null:
		_lid_root.visible = lid_hp > 0
	if _lid_brass_band != null:
		_lid_brass_band.visible = lid_hp >= 2
	if _lid_cracks != null:
		_lid_cracks.visible = lid_hp == 1


func _apply_flag_visuals() -> void:
	if _flag_mat == null:
		return
	if is_defeated:
		_flag_mat.albedo_color = Color(0.98, 0.965, 0.933) # #FAF6EE 奶白合格旗
		if _flag_x_overlay != null:
			_flag_x_overlay.visible = false
		if _flag_check_overlay != null:
			_flag_check_overlay.visible = true
	elif phase >= 2:
		_flag_mat.albedo_color = Color(0.85, 0.23, 0.17) # #D93B2B 朱红 ✗
		if _flag_x_overlay != null:
			_flag_x_overlay.visible = true
		if _flag_check_overlay != null:
			_flag_check_overlay.visible = false
	else:
		_flag_mat.albedo_color = Color(0.95, 0.86, 0.47) # #F2DC78 淡黄
		if _flag_x_overlay != null:
			_flag_x_overlay.visible = false
		if _flag_check_overlay != null:
			_flag_check_overlay.visible = false


func _update_visual_animations(delta: float) -> void:
	if _visual_root == null or _body_pivot == null:
		return
	# 翻转朝向（仅改变 X 朝向，避免影响 Z 正面深度）
	_visual_root.scale.x = lerpf(_visual_root.scale.x, 1.0 if _facing >= 0.0 else -1.0, minf(1.0, delta * 14.0))

	var is_upside_down: bool = (state == BossState.FLIPPED or state == BossState.FLIP_TAIL_WINDOW)
	var target_body_rot_z: float = PI if is_upside_down else 0.0
	if state == BossState.DASH_TELEGRAPH:
		target_body_rot_z = -0.14
	elif state == BossState.STUN_BRIEF:
		target_body_rot_z = sin(_anim_time * 26.0) * 0.12
	_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, target_body_rot_z, minf(1.0, delta * 12.0))

	var target_body_y: float = 1.12 if is_upside_down else 0.90
	_body_pivot.position.y = lerpf(_body_pivot.position.y, target_body_y, minf(1.0, delta * 10.0))

	# 滚轮转速：翻肚皮时狂转，平地随滚动旋转
	var wheel_spin: float = 0.0
	if is_upside_down:
		wheel_spin = 18.0 * delta
	elif state == BossState.DASH_CHARGE or state == BossState.DASH_SLIDE_CRASH:
		wheel_spin = 16.0 * delta
	elif state == BossState.SLOW_ROLL and _roll_pause_timer <= 0.0:
		wheel_spin = 5.0 * delta
	for w in [_wheel_main_l, _wheel_main_r, _aux_wheel_l, _aux_wheel_r]:
		if w != null:
			w.rotation.z -= wheel_spin

	# 小测量爪：待机蹭地探距，翻肚皮慌张乱扒拉！
	var claw_angle: float = 0.0
	if is_upside_down:
		claw_angle = sin(_anim_time * 24.0) * 0.72
	elif state == BossState.DORMANT:
		claw_angle = -0.25 + sin(_anim_time * 4.5) * 0.22
	if _claw_l != null:
		_claw_l.rotation.z = claw_angle
	if _claw_r != null:
		_claw_r.rotation.z = -claw_angle

	# 尾旗摆动
	if _flag_pivot != null:
		if is_upside_down:
			_flag_pivot.rotation.z = sin(_anim_time * 28.0) * 0.18
		elif is_defeated:
			_flag_pivot.rotation.z = sin(_anim_time * 2.4) * 0.06
		else:
			_flag_pivot.rotation.z = sin(_anim_time * 4.8) * 0.09

	# 防撞耳：P2 弹出“咔哒”准备锁底闸
	var target_ear_y: float = 0.62 if (phase >= 2 or state == BossState.PHASE_TRANSITION) else 0.16
	if _ear_l != null:
		_ear_l.position.y = lerpf(_ear_l.position.y, target_ear_y, minf(1.0, delta * 10.0))
	if _ear_r != null:
		_ear_r.position.y = lerpf(_ear_r.position.y, target_ear_y, minf(1.0, delta * 10.0))

	# 铁铲谢幕摊平变永久金色斜坡
	if _front_plow_pivot != null:
		var target_plow_rot: float = deg_to_rad(-112.0) if _plow_unfolded else 0.0
		_front_plow_pivot.rotation.z = lerp_angle(_front_plow_pivot.rotation.z, target_plow_rot, minf(1.0, delta * 4.2))
	if _plow_mat != null:
		var target_plow_col: Color = Color(0.86, 0.68, 0.28) if _plow_unfolded else Color(0.165, 0.184, 0.22)
		_plow_mat.albedo_color = _plow_mat.albedo_color.lerp(target_plow_col, minf(1.0, delta * 3.0))


func _update_lights_and_tints(_delta: float) -> void:
	if _chassis_mat != null:
		if _hurt_flash_timer > 0.0:
			_chassis_mat.albedo_color = Color(1.0, 0.94, 0.78)
			_chassis_mat.emission_enabled = true
			_chassis_mat.emission = Color(1.0, 0.86, 0.42)
			_chassis_mat.emission_energy_multiplier = 1.6
		else:
			_chassis_mat.albedo_color = Color(0.72, 0.35, 0.20) if phase == 1 else Color(0.76, 0.26, 0.16)
			_chassis_mat.emission_enabled = false

	if _belly_mat != null:
		var pulse: float = 0.8 + 0.65 * sin(_anim_time * 9.0) if (state == BossState.FLIPPED or state == BossState.FLIP_TAIL_WINDOW) else 0.35
		_belly_mat.emission_energy_multiplier = pulse

	if _chimney_glow_mat != null:
		if state == BossState.RIVET_TELEGRAPH:
			_chimney_glow_mat.emission_enabled = true
			_chimney_glow_mat.emission = Color(1.0, 0.45, 0.12)
			_chimney_glow_mat.emission_energy_multiplier = 2.8
		else:
			_chimney_glow_mat.emission_enabled = false

	if _headlight_mat != null:
		if _lamp_blink_timer > 0.0:
			var blink_on: bool = fmod(_lamp_blink_timer, 0.36) > 0.16
			_headlight_mat.emission = Color(1.0, 0.95, 0.80)
			_headlight_mat.emission_energy_multiplier = 3.8 if blink_on else 0.8
		elif state == BossState.DASH_TELEGRAPH or state == BossState.DASH_CHARGE:
			_headlight_mat.emission = Color(1.0, 0.88, 0.20)
			_headlight_mat.emission_energy_multiplier = 3.8
		elif state == BossState.FLIPPED or state == BossState.FLIP_TAIL_WINDOW or state == BossState.STUN_BRIEF:
			_headlight_mat.emission = Color(0.45, 0.78, 1.0)
			_headlight_mat.emission_energy_multiplier = 1.6
		else:
			_headlight_mat.emission = Color(1.0, 0.94, 0.78)
			_headlight_mat.emission_energy_multiplier = 2.0


func _spawn_popup_text(txt: String, col: Color) -> void:
	if _popup_cd > 0.0:
		return
	_popup_cd = 0.45
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.top_level = true
	lbl.text = txt
	lbl.modulate = col
	lbl.font_size = 34
	lbl.outline_size = 8
	lbl.pixel_size = 0.011
	lbl.font = _sys_font
	parent_node.add_child(lbl)
	lbl.global_position = global_position + Vector3(0.0, 2.35, 0.45)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 0.85, 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.72).set_delay(0.22)
	tw.chain().tween_callback(lbl.queue_free)


func _spawn_steam_puff() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	for _i in range(3):
		var puff := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = randf_range(0.14, 0.24)
		sph.height = sph.radius * 2.0
		puff.mesh = sph
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.95, 0.92, 0.85, 0.65)
		puff.set_surface_override_material(0, mat)
		parent_node.add_child(puff)
		puff.global_position = global_position + Vector3(-_facing * 1.0, 1.85, randf_range(-0.2, 0.2))
		var target := puff.global_position + Vector3(randf_range(-0.4, 0.4), randf_range(0.9, 1.6), 0.0)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "global_position", target, 0.55)
		tw.tween_property(puff, "scale", Vector3(2.2, 2.2, 2.2), 0.55)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.55)
		tw.chain().tween_callback(puff.queue_free)


func _spawn_brass_band_flyoff() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	for side in [-1.0, 1.0]:
		var shard := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.85, 0.16, 0.20)
		shard.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.85, 0.62, 0.22)
		mat.metallic = 0.85
		mat.roughness = 0.28
		shard.set_surface_override_material(0, mat)
		parent_node.add_child(shard)
		shard.global_position = global_position + Vector3(side * 0.6, 1.65, 0.3)
		var target := shard.global_position + Vector3(side * randf_range(2.2, 3.8), randf_range(1.6, 2.8), randf_range(-0.4, 0.4))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(shard, "global_position", target, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(shard, "rotation", Vector3(0.0, 0.0, side * 6.0), 0.55)
		tw.tween_property(shard, "scale", Vector3.ZERO, 0.55).set_delay(0.20)
		tw.chain().tween_callback(shard.queue_free)


func _spawn_porcelain_shards() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	for _i in range(8):
		var sh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s: float = randf_range(0.16, 0.30)
		bm.size = Vector3(s, s * 0.65, s * 0.5)
		sh.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.96, 0.94, 0.90, 0.92)
		sh.set_surface_override_material(0, mat)
		parent_node.add_child(sh)
		sh.global_position = global_position + Vector3(randf_range(-0.7, 0.7), 1.72, randf_range(-0.3, 0.3))
		var target := sh.global_position + Vector3(randf_range(-2.6, 2.6), randf_range(1.4, 3.2), randf_range(-0.5, 0.5))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sh, "global_position", target, 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(sh, "rotation", Vector3(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), randf_range(-6.0, 6.0)), 0.52)
		tw.tween_property(sh, "scale", Vector3.ZERO, 0.52).set_delay(0.15)
		tw.chain().tween_callback(sh.queue_free)


func _spawn_impact_burst(pos: Vector3, col: Color, count: int) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	for _i in range(count):
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.12, 0.12)
		sp.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 2.4
		sp.set_surface_override_material(0, mat)
		parent_node.add_child(sp)
		sp.global_position = pos
		var vel := Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 1.2), randf_range(-0.3, 0.3)).normalized() * randf_range(1.6, 3.6)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sp, "global_position", pos + vel, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(sp, "scale", Vector3.ZERO, 0.30)
		tw.chain().tween_callback(sp.queue_free)
