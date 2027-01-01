class_name BossPinballBeetle
extends CharacterBody3D

## #1 Boss「铆钉滚筒兽 · 双向弹球狂欢白盒版」（F6 独立原型）
## 与 F5 的 BossRollerBeetle 完全解耦，严禁 extends TestEnemy 或改动旧脚本！
##
## Critic 定案数值：
## - 48 HP（24 + 24 硬锁转阶段）
## - 高速重冲（&"heavy"）：P1 17 m/s / P2 20 m/s，前摇 0.85s / 0.70s（叮铃 + 红金冲刺线预警）
## - 前 2 次重冲撞击前最后 0.35s 给 0.35x 慢镜 + 头顶 [B+LB] 闪烁（成功重弹 1 次后自动关）
## - 附带 1 招轻火星铆钉弹（&"light", can_swallow = true）方便同场测 0 耗蓝轻 LB + D-60 吞弹反吐
## - 光滑弧形铜笠防跳背无脑下砸：纯 B/F 砸背 0 伤敲锣弹飞（vx=±10.0, vy=11.0）；翻肚皮可吃 1 次 B/F 4 伤
## - B+LB 对撞爆飞：主角 26~28 m/s、Boss 25~28 m/s；Boss 狂欢限速 [12.0, 30.0] m/s（6 子步防穿墙）
## - 击败设 permanently_defeated = true，翻白格合格旗 + 闪灯 + 飘字，支持 R 秒重打

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal heavy_clash_started(boss_vel: Vector3, player_vel: Vector3)
signal defeated_signal
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)

enum BossState {
	DORMANT,
	PATROL,
	HEAVY_TELEGRAPH,
	HEAVY_CHARGE,
	RIVET_TELEGRAPH,
	RIVET_FIRE,
	PINBALL_FLIGHT,
	STUN_FLIPPED,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 48
const PHASE_2_THRESHOLD: int = 24
const HEAVY_CHARGE_SPEED_P1: float = 17.0
const HEAVY_CHARGE_SPEED_P2: float = 20.0
const HEAVY_TELEGRAPH_P1: float = 0.85
const HEAVY_TELEGRAPH_P2: float = 0.70
const SLOWMO_LEAD_SEC: float = 0.35
const SLOWMO_SCALE: float = 0.35
const SLOWMO_MAX_REAL_SEC: float = 1.25

const PINBALL_NO_DAMP_UNTIL: float = 2.2
const PINBALL_LINEAR_DAMP: float = 1.6
const PINBALL_DEFAULT_DURATION: float = 3.4
const PINBALL_MAX_DURATION: float = 5.0
const PINBALL_MIN_SPEED: float = 12.0
const PINBALL_MAX_SPEED: float = 30.0

# 24m x 12.8m 厅内安全物理内界（Boss 底座 y=0，碰撞中心 y=+0.92，半径约 1.15m）
const ARENA_MIN_X: float = -10.85
const ARENA_MAX_X: float = 10.85
const ARENA_MIN_Y: float = 0.0
const ARENA_MAX_Y: float = 10.95
const HIT_CENTER_OFFSET_Y: float = 0.92
const PINBALL_RADIUS: float = 1.12

# 对外鸭子类型契约（供 EevoPlayer 与控制器查询）
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var phase: int = 1
var is_defeated: bool = false
var permanently_defeated: bool = false
var is_telegraphing: bool = false
var is_parryable: bool = false
var is_grabbed: bool = false
var is_flung: bool = false
var stun_timer: float = 0.0
var attack_weight: StringName = &"light"

var audio_chime: AudioChime = null
var state: BossState = BossState.PATROL
var has_succeeded_heavy_parry_once: bool = false
var heavy_charges_started: int = 0
var is_tutorial_slowmo_active: bool = false

# 弹球狂欢飞行状态
var pinball_timer: float = 0.0
var pinball_duration: float = PINBALL_DEFAULT_DURATION

var _player_ref: Node3D = null
var _home_pos: Vector3 = Vector3(5.2, 0.0, 0.0)
var _facing: float = -1.0
var _state_timer: float = 0.0
var _anim_time: float = 0.0
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _popup_cd: float = 0.0
var _next_action_idx: int = 0
var _slowmo_real_elapsed: float = 0.0
var _slowmo_applied_this_charge: bool = false
var _belly_slam_used: bool = false
var _rejected_heavy_vel: Vector3 = Vector3.ZERO
var _trail_timer: float = 0.0
var _stuck_timer: float = 0.0
var _stuck_anchor: Vector3 = Vector3.ZERO
var _lamp_blink_timer: float = 0.0
var _last_heavy_response: Dictionary = {"preserve_vx": false, "bounce_vy": 11.0, "grant_overcharge": true}

# 10 块几何外壳节点（暖赤铜 + #FF5420 橙红火星拖尾强区分）
var _visual_root: Node3D = null
var _body_pivot: Node3D = null
var _chassis_mat: StandardMaterial3D = null
var _dome_mat: StandardMaterial3D = null
var _flag_mat: StandardMaterial3D = null
var _headlight_mat: StandardMaterial3D = null
var _flag_x_overlay: Node3D = null
var _flag_check_overlay: Node3D = null
var _wheel_l: Node3D = null
var _wheel_r: Node3D = null
var _aux_wheel_l: Node3D = null
var _aux_wheel_r: Node3D = null
var _claw_l: Node3D = null
var _claw_r: Node3D = null
var _dash_line: MeshInstance3D = null
var _heavy_ring: MeshInstance3D = null
var _prompt_label: Label3D = null
var _defeat_label: Label3D = null
var _sys_font: SystemFont = null


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	axis_lock_linear_z = true
	_home_pos = global_position
	_init_font()
	_ensure_collider()
	_build_visual_rig()
	_apply_flag_visuals()
	_enter_state(BossState.PATROL, 0.95)


func _exit_tree() -> void:
	_end_tutorial_slowmo()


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
	var col := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col == null:
		col = CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = Vector3(2.45, 1.82, 2.2)
		col.shape = box
		col.position = Vector3(0.0, 0.91, 0.0)
		add_child(col)


## 组装 10 块几何外壳（暖赤铜底盘 + 光滑弧形铜笠 + 木辐车轮 + 尾旗 + 车灯 + 冲刺红金导轨）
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

	_chassis_mat = StandardMaterial3D.new()
	_chassis_mat.albedo_color = Color(0.76, 0.31, 0.16) # 暖赤铜底色
	_chassis_mat.metallic = 0.58
	_chassis_mat.roughness = 0.38

	_dome_mat = StandardMaterial3D.new()
	_dome_mat.albedo_color = Color(0.92, 0.42, 0.18) # 亮光光滑弧形铜笠
	_dome_mat.metallic = 0.72
	_dome_mat.roughness = 0.18

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.68, 0.30)
	brass_mat.metallic = 0.80
	brass_mat.roughness = 0.28

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.42, 0.26, 0.15)
	wood_mat.roughness = 0.74

	var plow_mat := StandardMaterial3D.new()
	plow_mat.albedo_color = Color(0.20, 0.19, 0.22)
	plow_mat.metallic = 0.75
	plow_mat.roughness = 0.36

	var belly_mat := StandardMaterial3D.new()
	belly_mat.albedo_color = Color(1.0, 0.74, 0.30)
	belly_mat.emission_enabled = true
	belly_mat.emission = Color(1.0, 0.64, 0.18)
	belly_mat.emission_energy_multiplier = 1.0

	_headlight_mat = StandardMaterial3D.new()
	_headlight_mat.albedo_color = Color(1.0, 0.94, 0.76)
	_headlight_mat.emission_enabled = true
	_headlight_mat.emission = Color(1.0, 0.86, 0.56)
	_headlight_mat.emission_energy_multiplier = 2.2

	_flag_mat = StandardMaterial3D.new()
	_flag_mat.albedo_color = Color(0.96, 0.86, 0.44)
	_flag_mat.roughness = 0.62

	# 1. 赤铜主车身
	var chassis := MeshInstance3D.new()
	chassis.name = "ChassisDome"
	var cm := SphereMesh.new()
	cm.radius = 1.22
	cm.height = 1.38
	cm.is_hemisphere = true
	chassis.mesh = cm
	chassis.scale = Vector3(1.06, 1.0, 0.78)
	chassis.position = Vector3(0.0, -0.34, 0.0)
	chassis.set_surface_override_material(0, _chassis_mat)
	_body_pivot.add_child(chassis)

	# 2. 黄铜铆钉腰带
	var belt := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.58, 0.16, 1.88)
	belt.mesh = bm
	belt.position = Vector3(0.0, -0.32, 0.0)
	belt.set_surface_override_material(0, brass_mat)
	_body_pivot.add_child(belt)

	# 3. 光滑弧形铜笠（无平顶，视觉明示 B/F 砸背会滑开弹飞）
	var cap := MeshInstance3D.new()
	cap.name = "SmoothCopperCap"
	var cap_sph := SphereMesh.new()
	cap_sph.radius = 1.08
	cap_sph.height = 0.82
	cap_sph.is_hemisphere = true
	cap.mesh = cap_sph
	cap.scale = Vector3(1.05, 1.0, 0.82)
	cap.position = Vector3(-0.04, 0.30, 0.0)
	cap.set_surface_override_material(0, _dome_mat)
	_body_pivot.add_child(cap)

	# 4. 暖金橙软肚皮（翻肚皮朝上时清晰可见）
	var belly := MeshInstance3D.new()
	var belly_sph := SphereMesh.new()
	belly_sph.radius = 0.86
	belly_sph.height = 0.42
	belly.mesh = belly_sph
	belly.position = Vector3(0.0, -0.54, 0.0)
	belly.set_surface_override_material(0, belly_mat)
	_body_pivot.add_child(belly)

	# 5. 前锻铁圆铲
	var plow := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(0.30, 1.10, 1.90)
	plow.mesh = pb
	plow.position = Vector3(1.22, -0.22, 0.0)
	plow.rotation.z = deg_to_rad(-18.0)
	plow.set_surface_override_material(0, plow_mat)
	_body_pivot.add_child(plow)

	# 6. 大木辐主轮 & 辅助小轮
	_wheel_l = _create_wheel(0.45, 0.25, wood_mat, brass_mat)
	_wheel_l.position = Vector3(-0.62, -0.45, 0.86)
	_body_pivot.add_child(_wheel_l)

	_wheel_r = _create_wheel(0.45, 0.25, wood_mat, brass_mat)
	_wheel_r.position = Vector3(0.62, -0.45, 0.86)
	_body_pivot.add_child(_wheel_r)

	_aux_wheel_l = _create_wheel(0.24, 0.19, wood_mat, brass_mat)
	_aux_wheel_l.position = Vector3(-1.05, -0.64, 0.68)
	_body_pivot.add_child(_aux_wheel_l)

	_aux_wheel_r = _create_wheel(0.24, 0.19, wood_mat, brass_mat)
	_aux_wheel_r.position = Vector3(0.0, -0.64, -0.82)
	_body_pivot.add_child(_aux_wheel_r)

	# 7. 背侧短铜烟囱（喷火星铆钉弹）
	var chim := MeshInstance3D.new()
	var cc := CylinderMesh.new()
	cc.top_radius = 0.19
	cc.bottom_radius = 0.14
	cc.height = 0.64
	chim.mesh = cc
	chim.position = Vector3(-0.96, 0.62, 0.0)
	chim.rotation.z = deg_to_rad(14.0)
	chim.set_surface_override_material(0, brass_mat)
	_body_pivot.add_child(chim)

	# 8. 车头暖白车灯
	var lamp := MeshInstance3D.new()
	var ls := SphereMesh.new()
	ls.radius = 0.22
	ls.height = 0.44
	lamp.mesh = ls
	lamp.position = Vector3(1.10, 0.14, 0.22)
	lamp.set_surface_override_material(0, _headlight_mat)
	_body_pivot.add_child(lamp)

	# 9. 尾旗（P1 黄 / P2 朱红✗ / 击败白格合格旗）
	var flag_pivot := Node3D.new()
	flag_pivot.name = "TailFlagPivot"
	flag_pivot.position = Vector3(-1.24, -0.15, 0.0)
	_body_pivot.add_child(flag_pivot)

	var mast := MeshInstance3D.new()
	var mc := CylinderMesh.new()
	mc.top_radius = 0.04
	mc.bottom_radius = 0.055
	mc.height = 1.90
	mast.mesh = mc
	mast.position = Vector3(0.0, 0.95, 0.0)
	mast.set_surface_override_material(0, brass_mat)
	flag_pivot.add_child(mast)

	var cloth := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.88, 0.50, 0.05)
	cloth.mesh = cb
	cloth.position = Vector3(-0.44, 1.66, 0.0)
	cloth.set_surface_override_material(0, _flag_mat)
	flag_pivot.add_child(cloth)

	_flag_x_overlay = Node3D.new()
	_flag_x_overlay.position = Vector3(-0.44, 1.66, 0.04)
	var x_mat := StandardMaterial3D.new()
	x_mat.albedo_color = Color(0.98, 0.95, 0.88)
	for ang in [45.0, -45.0]:
		var bar := MeshInstance3D.new()
		var bar_m := BoxMesh.new()
		bar_m.size = Vector3(0.42, 0.08, 0.04)
		bar.mesh = bar_m
		bar.rotation.z = deg_to_rad(ang)
		bar.set_surface_override_material(0, x_mat)
		_flag_x_overlay.add_child(bar)
	flag_pivot.add_child(_flag_x_overlay)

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
	flag_pivot.add_child(_flag_check_overlay)

	# 10. 测量小铜爪
	_claw_l = _create_claw(brass_mat)
	_claw_l.position = Vector3(0.95, -0.56, 0.80)
	_body_pivot.add_child(_claw_l)
	_claw_r = _create_claw(brass_mat)
	_claw_r.position = Vector3(0.95, -0.56, -0.80)
	_body_pivot.add_child(_claw_r)

	# 红金冲刺预警导轨（重冲前摇显示）
	_dash_line = MeshInstance3D.new()
	_dash_line.name = "HeavyDashTelegraphLine"
	_dash_line.top_level = true
	var dl_mesh := BoxMesh.new()
	dl_mesh.size = Vector3(14.0, 0.14, 0.12)
	_dash_line.mesh = dl_mesh
	var dl_mat := StandardMaterial3D.new()
	dl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dl_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dl_mat.albedo_color = Color(1.0, 0.329, 0.125, 0.82) # #FF5420
	_dash_line.set_surface_override_material(0, dl_mat)
	_dash_line.visible = false
	add_child(_dash_line)

	# 重袭红金警示环
	_heavy_ring = MeshInstance3D.new()
	_heavy_ring.name = "HeavyWarningRing"
	var hr_mesh := TorusMesh.new()
	hr_mesh.inner_radius = 1.48
	hr_mesh.outer_radius = 1.72
	hr_mesh.rings = 32
	hr_mesh.ring_segments = 10
	_heavy_ring.mesh = hr_mesh
	_heavy_ring.rotation.x = deg_to_rad(90.0)
	var hr_mat := StandardMaterial3D.new()
	hr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hr_mat.albedo_color = Color(1.0, 0.42, 0.14, 0.90)
	_heavy_ring.set_surface_override_material(0, hr_mat)
	_heavy_ring.visible = false
	_body_pivot.add_child(_heavy_ring)

	# 头顶 [B+LB] 闪烁教学提示
	_prompt_label = Label3D.new()
	_prompt_label.text = "[B+LB]"
	_prompt_label.font_size = 56
	_prompt_label.pixel_size = 0.014
	_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt_label.no_depth_test = true
	_prompt_label.outline_size = 10
	_prompt_label.outline_modulate = Color(0.06, 0.05, 0.08, 0.96)
	_prompt_label.modulate = Color(1.0, 0.84, 0.24)
	if _sys_font != null:
		_prompt_label.font = _sys_font
	_prompt_label.position = Vector3(0.0, 2.75, 0.6)
	_prompt_label.visible = false
	add_child(_prompt_label)

	# 击败提示飘字
	_defeat_label = Label3D.new()
	_defeat_label.text = "试航合格！按 R 秒重打"
	_defeat_label.font_size = 48
	_defeat_label.pixel_size = 0.013
	_defeat_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_defeat_label.no_depth_test = true
	_defeat_label.outline_size = 8
	_defeat_label.outline_modulate = Color(0.05, 0.08, 0.12, 0.95)
	_defeat_label.modulate = Color(0.98, 0.96, 0.82)
	if _sys_font != null:
		_defeat_label.font = _sys_font
	_defeat_label.position = Vector3(0.0, 3.05, 0.5)
	_defeat_label.visible = false
	add_child(_defeat_label)


func _create_wheel(radius: float, thickness: float, wood_mat: Material, rim_mat: Material) -> Node3D:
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
	var sb := BoxMesh.new()
	sb.size = Vector3(radius * 1.7, radius * 0.28, thickness + 0.04)
	for ang in [0.0, 90.0]:
		var sp := MeshInstance3D.new()
		sp.mesh = sb
		sp.rotation.z = deg_to_rad(ang)
		sp.set_surface_override_material(0, wood_mat)
		n.add_child(sp)
	return n


func _create_claw(mat: Material) -> Node3D:
	var c := Node3D.new()
	var arm := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.45, 0.10, 0.10)
	arm.mesh = bm
	arm.position = Vector3(0.20, 0.0, 0.0)
	arm.set_surface_override_material(0, mat)
	c.add_child(arm)
	return c


## ── 对外鸭子类型契约 ──
func get_attack_weight() -> StringName:
	return attack_weight


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)


func get_hit_half_extents() -> Vector2:
	if state == BossState.PINBALL_FLIGHT:
		return Vector2(1.22, 1.02)
	return Vector2(1.36, 0.94)


func allows_safe_bounce() -> bool:
	return not is_defeated


func get_heavy_impact_response() -> Dictionary:
	return _last_heavy_response


func get_rejected_heavy_bounce_vel() -> Vector3:
	var v: Vector3 = _rejected_heavy_vel
	_rejected_heavy_vel = Vector3.ZERO
	return v


func get_rejected_heavy_bounce_vy() -> float:
	var vy: float = _rejected_heavy_vel.y
	_rejected_heavy_vel = Vector3.ZERO
	return vy


func get_state_label() -> String:
	match state:
		BossState.DORMANT: return "待机测线"
		BossState.PATROL: return "巡航蓄势"
		BossState.HEAVY_TELEGRAPH: return "重冲前摇！准备 [B+LB]"
		BossState.HEAVY_CHARGE: return "高速重冲！[B+LB] 对撞"
		BossState.RIVET_TELEGRAPH: return "烟囱蓄火"
		BossState.RIVET_FIRE: return "轻火星弹（可单按 LB 吞弹）"
		BossState.PINBALL_FLIGHT: return "弹球狂欢飞行！"
		BossState.STUN_FLIPPED: return "翻肚皮！（B/F 4 伤）"
		BossState.PHASE_TRANSITION: return "P2 加速换旗！"
		BossState.DEFEATED: return "试航合格（R 重打）"
	return ""


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_popup_cd = maxf(0.0, _popup_cd - delta)
	_lamp_blink_timer = maxf(0.0, _lamp_blink_timer - delta)

	if is_tutorial_slowmo_active:
		_slowmo_real_elapsed += delta / maxf(0.05, Engine.time_scale)
		if _slowmo_real_elapsed >= SLOWMO_MAX_REAL_SEC:
			_end_tutorial_slowmo()

	match state:
		BossState.DORMANT:
			global_position.y = 0.0
			velocity = Vector3.ZERO
		BossState.PATROL:
			_process_patrol(delta)
		BossState.HEAVY_TELEGRAPH:
			_process_heavy_telegraph(delta)
		BossState.HEAVY_CHARGE:
			_process_heavy_charge(delta)
		BossState.RIVET_TELEGRAPH:
			_process_rivet_telegraph(delta)
		BossState.RIVET_FIRE:
			_process_rivet_fire(delta)
		BossState.PINBALL_FLIGHT:
			_process_pinball_flight(delta)
		BossState.STUN_FLIPPED:
			_process_stun_flipped(delta)
		BossState.PHASE_TRANSITION:
			_process_phase_transition(delta)
		BossState.DEFEATED:
			global_position.y = move_toward(global_position.y, 0.0, 14.0 * delta)
			velocity = Vector3.ZERO

	_update_visuals(delta)
	global_position.z = 0.0


func _enter_state(next: BossState, timer: float = 0.0) -> void:
	state = next
	_state_timer = timer
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	if next != BossState.HEAVY_TELEGRAPH and next != BossState.HEAVY_CHARGE:
		_end_tutorial_slowmo()
	if next == BossState.STUN_FLIPPED:
		stun_timer = maxf(stun_timer, timer)
		_belly_slam_used = false
	else:
		stun_timer = 0.0
	if next == BossState.PINBALL_FLIGHT:
		_stuck_timer = 0.0
		_stuck_anchor = global_position


func _process_patrol(delta: float) -> void:
	global_position.y = move_toward(global_position.y, 0.0, 18.0 * delta)
	_face_player()
	var target_x: float = clampf(-_facing * 5.6, -7.8, 7.8)
	var patrol_spd: float = 5.2 if phase == 1 else 6.6
	var prev_x: float = global_position.x
	global_position.x = move_toward(global_position.x, target_x, patrol_spd * delta)
	velocity = Vector3((global_position.x - prev_x) / maxf(0.001, delta), 0.0, 0.0)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_pick_next_attack()


func _pick_next_attack() -> void:
	_face_player()
	# 节奏以高速重冲为主（约 2/3），穿插轻火星铆钉弹供单按 LB 吞弹体验
	match _next_action_idx % 3:
		0, 2:
			_start_heavy_telegraph()
		1:
			_start_rivet_telegraph()
	_next_action_idx += 1


func _start_heavy_telegraph() -> void:
	_face_player()
	heavy_charges_started += 1
	_slowmo_applied_this_charge = false
	var dur: float = HEAVY_TELEGRAPH_P1 if phase == 1 else HEAVY_TELEGRAPH_P2
	_enter_state(BossState.HEAVY_TELEGRAPH, dur)
	attack_weight = &"heavy"
	velocity = Vector3.ZERO
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()
		audio_chime.play_beetle_steam_chug()


func _process_heavy_telegraph(delta: float) -> void:
	_state_timer -= delta
	attack_weight = &"heavy"
	global_position.y = move_toward(global_position.y, 0.0, 16.0 * delta)
	is_parryable = _state_timer <= 0.35
	is_telegraphing = is_parryable

	# 前 2 次重冲且未成功重弹过：撞击前最后 0.35s 触发 0.35x 慢镜 + 头顶 [B+LB] 闪烁
	if _state_timer <= SLOWMO_LEAD_SEC and not _slowmo_applied_this_charge:
		_slowmo_applied_this_charge = true
		if heavy_charges_started <= 2 and not has_succeeded_heavy_parry_once:
			_begin_tutorial_slowmo()

	if _state_timer <= 0.0:
		var spd: float = HEAVY_CHARGE_SPEED_P1 if phase == 1 else HEAVY_CHARGE_SPEED_P2
		_enter_state(BossState.HEAVY_CHARGE, 1.35)
		attack_weight = &"heavy"
		is_parryable = true
		velocity = Vector3(_facing * spd, 0.0, 0.0)
		_trail_timer = 0.0
		# 如果仍是教学前 2 次重冲，把慢镜保持到撞击或结束
		if heavy_charges_started <= 2 and not has_succeeded_heavy_parry_once and not is_tutorial_slowmo_active:
			_begin_tutorial_slowmo()


func _process_heavy_charge(delta: float) -> void:
	var spd: float = HEAVY_CHARGE_SPEED_P1 if phase == 1 else HEAVY_CHARGE_SPEED_P2
	velocity = Vector3(_facing * spd, 0.0, 0.0)
	attack_weight = &"heavy"
	is_parryable = true
	global_position.x += velocity.x * delta
	global_position.y = 0.0

	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.03
		_spawn_spark_trail()

	_state_timer -= delta
	if global_position.x <= ARENA_MIN_X or global_position.x >= ARENA_MAX_X or _state_timer <= 0.0:
		global_position.x = clampf(global_position.x, ARENA_MIN_X, ARENA_MAX_X)
		_end_tutorial_slowmo()
		velocity = Vector3.ZERO
		_enter_state(BossState.PATROL, 0.78 if phase == 1 else 0.62)


func _start_rivet_telegraph() -> void:
	_face_player()
	_enter_state(BossState.RIVET_TELEGRAPH, 0.48)
	attack_weight = &"light"
	velocity = Vector3.ZERO
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()


func _process_rivet_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.RIVET_FIRE, 0.35)
		_fire_light_rivet()


func _process_rivet_fire(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.PATROL, 0.85 if phase == 1 else 0.68)


func _fire_light_rivet() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := EnemyProjectile.new()
	proj.name = "BossLightRivet"
	proj.owner_enemy = self
	proj.can_swallow = true

	var shape := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.30
	shape.shape = sph
	proj.add_child(shape)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var mesh := SphereMesh.new()
	mesh.radius = 0.30
	mesh.height = 0.60
	orb.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.56, 0.22)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.33, 0.12)
	mat.emission_energy_multiplier = 2.6
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	proj.global_position = Vector3(global_position.x + _facing * 1.15, 1.35, 0.0)
	proj.velocity = Vector3(_facing * 7.8, 0.0, 0.0)
	boss_feedback.emit("轻火星弹！单按 LB 免费吞弹反吐（0 耗蓝）", Color(1.0, 0.72, 0.34))


func _process_pinball_flight(delta: float) -> void:
	pinball_timer += delta
	if pinball_timer >= pinball_duration:
		# 狂欢硬收尾：顺势落回地面翻肚皮短暂可砸 4 伤
		global_position.y = maxf(ARENA_MIN_Y, global_position.y)
		velocity = Vector3.ZERO
		_enter_state(BossState.STUN_FLIPPED, 2.0)
		return

	var spd: float = velocity.length()
	if spd < 0.05:
		velocity = Vector3(-_facing * 0.6, 0.8, 0.0).normalized() * PINBALL_MIN_SPEED
		spd = PINBALL_MIN_SPEED
	if pinball_timer >= PINBALL_NO_DAMP_UNTIL:
		spd = spd * maxf(0.0, 1.0 - PINBALL_LINEAR_DAMP * delta)
	spd = clampf(spd, PINBALL_MIN_SPEED, PINBALL_MAX_SPEED)
	velocity = velocity.normalized() * spd

	# 强开最多 6 子步防高速穿出 24m x 12.8m 厅墙
	var substeps: int = 1
	if spd > 13.0:
		substeps = clampi(int(ceilf((spd * delta) / 0.16)), 2, 6)
	var step_dt: float = delta / float(substeps)
	for _s in range(substeps):
		global_position += velocity * step_dt
		var bounced: bool = false
		if global_position.x < ARENA_MIN_X:
			global_position.x = ARENA_MIN_X
			velocity.x = absf(velocity.x)
			bounced = true
		elif global_position.x > ARENA_MAX_X:
			global_position.x = ARENA_MAX_X
			velocity.x = -absf(velocity.x)
			bounced = true
		if global_position.y < ARENA_MIN_Y:
			global_position.y = ARENA_MIN_Y
			velocity.y = absf(velocity.y)
			if absf(velocity.y) < 5.0:
				velocity.y = 8.0
			bounced = true
		elif global_position.y > ARENA_MAX_Y:
			global_position.y = ARENA_MAX_Y
			velocity.y = -absf(velocity.y)
			bounced = true
		if bounced:
			var b_spd: float = clampf(velocity.length(), PINBALL_MIN_SPEED, PINBALL_MAX_SPEED)
			velocity = velocity.normalized() * b_spd
			if audio_chime != null:
				audio_chime.play_bounce_boing()
			camera_shake_requested.emit(0.14, 0.08)

	# 防卡死保底：连续 0.35s 位移 < 0.25m 强制轻弹出回厅心 (0, 5.5)
	if global_position.distance_to(_stuck_anchor) < 0.25:
		_stuck_timer += delta
		if _stuck_timer >= 0.35:
			rescue_to_center()
	else:
		_stuck_timer = 0.0
		_stuck_anchor = global_position

	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.025
		_spawn_spark_trail()


## 防卡死救援：朝厅心 (0.0, 5.5) 以 18 m/s 弹出脱困
func rescue_to_center() -> void:
	_stuck_timer = 0.0
	_stuck_anchor = global_position
	var to_center := Vector3(0.0 - global_position.x, 5.5 - get_hit_center().y, 0.0)
	if to_center.length_squared() < 0.04:
		to_center = Vector3(1.0, 1.0, 0.0)
	velocity = to_center.normalized() * 18.0


## 外部机关（撞柱 / 拨板 / 大奖钟）统一修改 Boss 弹球速度并严格钳制 [12.0, 30.0]
func set_pinball_velocity(new_vel: Vector3, extend_sec: float = 0.0) -> void:
	if state != BossState.PINBALL_FLIGHT:
		_enter_state(BossState.PINBALL_FLIGHT, 0.0)
		pinball_timer = 0.0
		pinball_duration = PINBALL_DEFAULT_DURATION
	if extend_sec > 0.0:
		pinball_duration = minf(PINBALL_MAX_DURATION, pinball_duration + extend_sec)
	var v := Vector3(new_vel.x, new_vel.y, 0.0)
	if v.length_squared() < 0.01:
		v = Vector3(0.0, 1.0, 0.0)
	var spd: float = clampf(v.length(), PINBALL_MIN_SPEED, PINBALL_MAX_SPEED)
	velocity = v.normalized() * spd


func _process_stun_flipped(delta: float) -> void:
	_state_timer -= delta
	stun_timer = maxf(0.0, _state_timer)
	global_position.y = move_toward(global_position.y, 0.0, 18.0 * delta)
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		_enter_state(BossState.PATROL, 0.72 if phase == 1 else 0.55)


func _process_phase_transition(delta: float) -> void:
	_state_timer -= delta
	global_position.y = move_toward(global_position.y, 0.0, 16.0 * delta)
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		_enter_state(BossState.PATROL, 0.55)


## ★ 重钟弹反成功（B+LB 对撞高速重冲）→ 双方 25~28 / 26~28 m/s 爆飞 + 开启双向弹球狂欢！
func on_heavy_parried(player_pos: Vector3, _aim_dir: Vector3 = Vector3.UP) -> void:
	if is_defeated or permanently_defeated:
		return
	has_succeeded_heavy_parry_once = true
	_end_tutorial_slowmo()

	var away_sign: float = 1.0 if global_position.x >= player_pos.x else -1.0
	var boss_spd: float = randf_range(25.0, 28.0)
	var player_spd: float = randf_range(26.0, 28.0)
	var boss_launch := Vector3(away_sign * 0.68, 0.73, 0.0).normalized() * boss_spd
	var player_launch := Vector3(-away_sign * 0.68, 0.73, 0.0).normalized() * player_spd

	pinball_timer = 0.0
	pinball_duration = PINBALL_DEFAULT_DURATION
	velocity = boss_launch
	_enter_state(BossState.PINBALL_FLIGHT, 0.0)
	_trail_timer = 0.0

	if _player_ref != null and _player_ref.has_method("enter_pinball_rally"):
		_player_ref.call("enter_pinball_rally", player_launch, PINBALL_DEFAULT_DURATION)

	heavy_clash_started.emit(boss_launch, player_launch)
	camera_shake_requested.emit(0.42, 0.25)
	hitstop_requested.emit(0.06)
	boss_feedback.emit("重钟爆弹！双方弹飞狂欢 · Y 拍拨板 · 撞顶棚金钟！", Color(1.0, 0.88, 0.28))


## 兼容轻弹反 / 通用弹反（不触发重钟爆飞，仅短震慑）
func on_parried(player_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if parry_tier == &"heavy" and (state == BossState.HEAVY_TELEGRAPH or state == BossState.HEAVY_CHARGE):
		on_heavy_parried(player_pos, Vector3.UP)
		return
	if is_defeated or permanently_defeated:
		return
	_end_tutorial_slowmo()
	velocity = Vector3.ZERO
	_enter_state(BossState.STUN_FLIPPED, 0.75)


## 统一伤害结算（严格执行 24 + 24 硬锁转阶段！）
func apply_damage_with_phase_lock(amount: int, source: StringName = &"pinball") -> int:
	if amount <= 0 or is_defeated or permanently_defeated or state == BossState.PHASE_TRANSITION:
		return 0
	_hurt_flash_timer = 0.14
	var old_hp: int = hp
	if phase == 1 and hp - amount <= PHASE_2_THRESHOLD:
		hp = PHASE_2_THRESHOLD
		phase = 2
		_end_tutorial_slowmo()
		_apply_flag_visuals()
		_enter_state(BossState.PHASE_TRANSITION, 1.0)
		hp_changed.emit(hp, max_hp, phase)
		phase_changed.emit(phase)
		boss_feedback.emit("P2 暴走换旗！重冲提速至 20 m/s（硬锁 24 HP）", Color(1.0, 0.42, 0.22))
		return old_hp - hp

	hp = maxi(0, hp - amount)
	hp_changed.emit(hp, max_hp, phase)
	if hp <= 0:
		_enter_defeated()
	elif source == &"jackpot":
		camera_shake_requested.emit(0.46, 0.28)
	return old_hp - hp


## 鸭子类型受击接口（防无脑跳背砸铜笠！）
func take_damage(amount: int, _hit_dir: Vector3, _cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated or permanently_defeated or state == BossState.PHASE_TRANSITION:
		return false
	if _hit_cooldown > 0.0 and not ignore_cooldown:
		return false

	var is_heavy_hit: bool = (
		hit_source == &"iron_ball"
		or hit_source == &"iron_jet"
		or hit_source == &"orange_bounce"
		or hit_source == &"orange_parry_boost"
	)

	# 1. 光滑弧形铜笠防跳背：直立时纯 B/F 砸背 = 0 伤敲锣弹飞（vx=±10.0, vy=11.0）
	if is_heavy_hit:
		if state != BossState.STUN_FLIPPED:
			var side: float = 1.0
			if _player_ref != null and _player_ref.global_position.x < global_position.x:
				side = -1.0
			_rejected_heavy_vel = Vector3(side * 10.0, 11.0, 0.0)
			if audio_chime != null:
				audio_chime.play_iron_clang()
			_spawn_boss_popup("滑溜！用 B+LB", Color(1.0, 0.80, 0.26))
			boss_feedback.emit("光滑铜笠滑开了！重冲时按 B+LB 对撞爆飞！", Color(1.0, 0.78, 0.30))
			return false
		# 翻肚皮时最多吃 1 次 B/F 重砸（4 伤）
		if _belly_slam_used:
			var side2: float = 1.0 if (_player_ref == null or _player_ref.global_position.x >= global_position.x) else -1.0
			_rejected_heavy_vel = Vector3(side2 * 8.0, 10.0, 0.0)
			return false
		_belly_slam_used = true
		_hit_cooldown = 0.20
		_last_heavy_response = {"preserve_vx": false, "bounce_vy": 11.5, "grant_overcharge": true}
		apply_damage_with_phase_lock(4, &"belly_slam")
		if audio_chime != null:
			audio_chime.play_iron_clang()
		_spawn_boss_popup("-4", Color(1.0, 0.86, 0.28))
		return true

	# 2. D-60 吞火星弹反吐（来自 0 耗蓝轻 LB）：3 伤并翻肚皮！
	if hit_source == &"swallow_shot":
		_hit_cooldown = 0.15
		apply_damage_with_phase_lock(3, &"swallow_shot")
		if not is_defeated and state != BossState.PHASE_TRANSITION:
			_enter_state(BossState.STUN_FLIPPED, 2.0)
		_spawn_boss_popup("-3 掀翻!", Color(0.45, 0.98, 0.90))
		return true

	# 3. 鞭击/跳踩在铜笠上 0 伤，翻肚皮可吃正常伤害
	if state != BossState.STUN_FLIPPED:
		if _popup_cd <= 0.0:
			_popup_cd = 0.65
			_spawn_boss_popup("太滑！用 B+LB", Color(1.0, 0.82, 0.36))
		return false

	_hit_cooldown = 0.18
	apply_damage_with_phase_lock(maxi(1, amount), hit_source)
	return true


func apply_stun(duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated or permanently_defeated or state == BossState.PINBALL_FLIGHT or state == BossState.STUN_FLIPPED:
		return
	_enter_state(BossState.STUN_FLIPPED, minf(duration, 1.5))


func _enter_defeated() -> void:
	is_defeated = true
	permanently_defeated = true
	hp = 0
	velocity = Vector3.ZERO
	_end_tutorial_slowmo()
	_enter_state(BossState.DEFEATED, 0.0)
	_apply_flag_visuals()
	if _defeat_label != null:
		_defeat_label.visible = true
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
	defeated_signal.emit()
	boss_feedback.emit("铆钉滚筒兽试航合格！按 R 秒重打 · F5/F6 对比手感", Color(0.98, 0.94, 0.72))


## 脱战 / 存档钟调用：若已永久击败绝不复活（防误复活）
func reset_to_full() -> void:
	if permanently_defeated:
		return
	_end_tutorial_slowmo()
	hp = MAX_HP
	phase = 1
	is_defeated = false
	global_position = _home_pos
	velocity = Vector3.ZERO
	_next_action_idx = 0
	_belly_slam_used = false
	pinball_timer = 0.0
	pinball_duration = PINBALL_DEFAULT_DURATION
	_apply_flag_visuals()
	_enter_state(BossState.PATROL, 0.95)
	hp_changed.emit(hp, max_hp, phase)


## 按 R 秒重打：强制清空永久击败标记并从头开打
func force_retry_reset() -> void:
	_end_tutorial_slowmo()
	hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	has_succeeded_heavy_parry_once = false
	heavy_charges_started = 0
	_next_action_idx = 0
	_belly_slam_used = false
	_rejected_heavy_vel = Vector3.ZERO
	pinball_timer = 0.0
	pinball_duration = PINBALL_DEFAULT_DURATION
	global_position = _home_pos
	velocity = Vector3.ZERO
	if _defeat_label != null:
		_defeat_label.visible = false
	_apply_flag_visuals()
	_enter_state(BossState.PATROL, 0.85)
	hp_changed.emit(hp, max_hp, phase)


func _begin_tutorial_slowmo() -> void:
	is_tutorial_slowmo_active = true
	_slowmo_real_elapsed = 0.0
	Engine.time_scale = SLOWMO_SCALE


func _end_tutorial_slowmo() -> void:
	if is_tutorial_slowmo_active:
		is_tutorial_slowmo_active = false
		_slowmo_real_elapsed = 0.0
		if _player_ref == null or not (_player_ref.get("has_swallowed_projectile") == true):
			Engine.time_scale = 1.0


func _face_player() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0


func _apply_flag_visuals() -> void:
	if _flag_mat == null:
		return
	if is_defeated:
		_flag_mat.albedo_color = Color(0.98, 0.96, 0.90) # 奶白合格旗底色
		if _flag_x_overlay != null:
			_flag_x_overlay.visible = false
		if _flag_check_overlay != null:
			_flag_check_overlay.visible = true
	elif phase == 2:
		_flag_mat.albedo_color = Color(0.88, 0.22, 0.16) # 朱红暴走旗
		if _flag_x_overlay != null:
			_flag_x_overlay.visible = true
		if _flag_check_overlay != null:
			_flag_check_overlay.visible = false
	else:
		_flag_mat.albedo_color = Color(0.96, 0.86, 0.44) # 淡黄测航旗
		if _flag_x_overlay != null:
			_flag_x_overlay.visible = false
		if _flag_check_overlay != null:
			_flag_check_overlay.visible = false


func _update_visuals(delta: float) -> void:
	if _visual_root != null:
		_visual_root.scale.x = 1.0 if _facing >= 0.0 else -1.0
	if _body_pivot != null:
		if state == BossState.PINBALL_FLIGHT:
			_body_pivot.rotation.z += delta * 12.0 * signf(velocity.x if absf(velocity.x) > 0.2 else 1.0)
		elif state == BossState.STUN_FLIPPED:
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, PI, minf(1.0, delta * 12.0))
		else:
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, 0.0, minf(1.0, delta * 12.0))

	if _wheel_l != null and _wheel_r != null:
		var spin: float = -velocity.x * 1.45 * delta
		_wheel_l.rotation.z += spin
		_wheel_r.rotation.z += spin
		if _aux_wheel_l != null:
			_aux_wheel_l.rotation.z += spin * 1.6
		if _aux_wheel_r != null:
			_aux_wheel_r.rotation.z += spin * 1.6

	if _claw_l != null and _claw_r != null:
		var wiggle: float = sin(_anim_time * (20.0 if state == BossState.STUN_FLIPPED else 4.0)) * 0.25
		_claw_l.rotation.z = wiggle
		_claw_r.rotation.z = -wiggle

	var show_heavy_warn: bool = (state == BossState.HEAVY_TELEGRAPH or state == BossState.HEAVY_CHARGE)
	if _heavy_ring != null:
		_heavy_ring.visible = show_heavy_warn
		if show_heavy_warn:
			var pulse: float = 1.0 + 0.14 * sin(_anim_time * 26.0)
			_heavy_ring.scale = Vector3(pulse, pulse, 1.0)
	if _dash_line != null:
		_dash_line.visible = (state == BossState.HEAVY_TELEGRAPH)
		if _dash_line.visible:
			_dash_line.global_position = Vector3(global_position.x + _facing * 7.0, 0.14, 0.30)

	if _prompt_label != null:
		var blink_prompt: bool = show_heavy_warn and not has_succeeded_heavy_parry_once and heavy_charges_started <= 2
		_prompt_label.visible = blink_prompt
		if blink_prompt:
			_prompt_label.modulate.a = 0.55 + 0.45 * absf(sin(_anim_time * 18.0))

	if _chassis_mat != null:
		if _hurt_flash_timer > 0.0:
			_chassis_mat.emission_enabled = true
			_chassis_mat.emission = Color(1.0, 0.85, 0.35)
			_chassis_mat.emission_energy_multiplier = 2.0
		elif state == BossState.PINBALL_FLIGHT:
			_chassis_mat.emission_enabled = true
			_chassis_mat.emission = Color(1.0, 0.329, 0.125) # #FF5420
			_chassis_mat.emission_energy_multiplier = 0.9
		else:
			_chassis_mat.emission_enabled = false

	if _headlight_mat != null:
		if is_defeated:
			var blink: float = 0.6 + 2.4 * maxf(0.0, sin(_anim_time * 7.0))
			_headlight_mat.emission = Color(0.98, 0.94, 0.72)
			_headlight_mat.emission_energy_multiplier = blink
		elif show_heavy_warn:
			_headlight_mat.emission = Color(1.0, 0.32, 0.10)
			_headlight_mat.emission_energy_multiplier = 3.8
		else:
			_headlight_mat.emission = Color(1.0, 0.86, 0.56)
			_headlight_mat.emission_energy_multiplier = 2.0


func _spawn_spark_trail() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var spark := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.36
	sph.height = 0.72
	spark.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.329, 0.125, 0.76) # #FF5420 橙红火星拖尾
	spark.set_surface_override_material(0, mat)
	parent_node.add_child(spark)
	spark.global_position = Vector3(global_position.x, global_position.y + HIT_CENTER_OFFSET_Y, -0.05)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(spark, "scale", Vector3(0.2, 0.2, 0.2), 0.22)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tw.chain().tween_callback(spark.queue_free)


func _spawn_boss_popup(text: String, color: Color) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 42
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.05, 0.06, 0.10, 0.95)
	lbl.modulate = color
	if _sys_font != null:
		lbl.font = _sys_font
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = Vector3(global_position.x, global_position.y + 2.45, 0.65)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 0.85, 0.82).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.82).set_delay(0.30)
	tw.chain().tween_callback(lbl.queue_free)
