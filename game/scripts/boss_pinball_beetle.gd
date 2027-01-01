class_name BossPinballBeetle
extends CharacterBody3D

## #1 Boss「铆钉滚筒兽 · 全方向高机动弹球猛兽」（F6 38×22m 宏大双层弹球厅版）
## 与 F5 的 BossRollerBeetle 完全解耦，严禁 extends TestEnemy 或改动旧脚本！
##
## 升级亮点（100 HP = 50 + 50 硬锁转阶段 · 8 招多样轮转 · 重冲降频不连出！）：
## 12 拍节奏循环（每 3 招非重冲周旋/给 X/J 机会 → 再接 1 招高潮蓄力重冲，重冲占比 25%~30% ≤ 40%！）：
##   0: TAIL_SWEEP_LIGHT   (轻甩尾横扫 · 0.60s 黄光 · 0 耗轻 LB 直接弹反震晕 1.1s！)
##   1: RIVET_BARRAGE      (扇形火星铆钉弹 · 3/4 颗可吞弹 → D-60 反吐 4 HP + 0.8s 短晕)
##   2: COOLING_VENT       (开盖散热喘息 · 2.4s/1.9s 黄金 X/J 输出窗，每刀 2 HP！)
##   3: GROUND_DASH        (★ 重冲 1：贴地火箭蓄力冲 25/29 m/s · B+LB 专属！)
##   4: LEAP_REPOSITION    (高抛物线机动大跳换位)
##   5: HOP_SHOCKWAVE      (跳砸贴地金波 BossGroundWave · 跳过/空中 X/J 下劈 pogo！)
##   6: TAIL_SWEEP_LIGHT   (轻甩尾横扫)
##   7: AERIAL_DIVE        (★ 重冲 2：高空斜向俯冲 27/31 m/s · B+LB 专属！)
##   8: COOLING_VENT       (开盖散热喘息)
##   9: RIVET_BARRAGE      (扇形火星铆钉弹)
##  10: HOP_SHOCKWAVE      (跳砸贴地金波)
##  11: UPWARD_RICOCHET    (★ 重冲 3：斜上蹿射 26/29 m/s 弹跳 1 次 · B+LB 专属！)
##
## X/J 普通攻击规则（不再处处 0 伤！）：
## - COOLING_VENT / STUN_FLIPPED / RIVET_BARRAGE / 背后斩击 → 2 HP 全额爽伤 + 亮金火花
## - 正面铁铲/普通移动中硬砍 → 1 HP 轻伤 + 叮当火花
## - 纯 B/F 砸直立光滑弧形铜笠 → 保持 0 伤敲锣弹飞防无脑跳背；散热/翻肚皮限 1 次 5 HP！
##
## 严守 D-68 对称规则：
## - 仅 B+LB 重钟弹反才会开启 pinball_vulnerable = true（套亮青白+旋转金环），单波封顶 18 HP（3.0s）！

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
	LEAP_REPOSITION,
	TAIL_SWEEP_TELEGRAPH,
	TAIL_SWEEP_ACTIVE,
	HOP_SHOCKWAVE,
	COOLING_VENT,
	HEAVY_TELEGRAPH,
	HEAVY_CHARGE,
	AERIAL_LEAP,
	AERIAL_TELEGRAPH,
	AERIAL_DIVE,
	UPWARD_TELEGRAPH,
	UPWARD_RICOCHET,
	RIVET_TELEGRAPH,
	RIVET_FIRE,
	PINBALL_FLIGHT,
	STUN_FLIPPED,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 100
const PHASE_2_THRESHOLD: int = 50

# 12 拍非重冲连发节奏表（重冲槽位仅 3, 7, 11 → 任意连续 10 招内最多 3 次重冲，绝不连续出现！）
const MOVE_CYCLE: Array[StringName] = [
	&"TAIL_SWEEP_LIGHT",
	&"RIVET_BARRAGE",
	&"COOLING_VENT",
	&"GROUND_DASH",
	&"LEAP_REPOSITION",
	&"HOP_SHOCKWAVE",
	&"TAIL_SWEEP_LIGHT",
	&"AERIAL_DIVE",
	&"COOLING_VENT",
	&"RIVET_BARRAGE",
	&"HOP_SHOCKWAVE",
	&"UPWARD_RICOCHET",
]

const HEAVY_MOVE_NAMES: Array[StringName] = [
	&"GROUND_DASH",
	&"AERIAL_DIVE",
	&"UPWARD_RICOCHET",
]

# 1) 轻型前铲/甩尾扫击（0 耗蓝轻 LB 直接弹反震晕 1.1s！）
const TAIL_SWEEP_TELEGRAPH_P1: float = 0.60
const TAIL_SWEEP_TELEGRAPH_P2: float = 0.50
const TAIL_SWEEP_ACTIVE_DUR: float = 0.26
const TAIL_SWEEP_SPEED: float = 12.5
const TAIL_SWEEP_PARRY_STUN: float = 1.10

# 2) 扇形火星铆钉弹幕（P1 3 颗 / P2 4 颗，全带 can_swallow = true）
const RIVET_COUNT_P1: int = 3
const RIVET_COUNT_P2: int = 4
const RIVET_TELEGRAPH_DUR: float = 0.48
const RIVET_INTERVAL: float = 0.22
const RIVET_SPEED: float = 9.2

# 3) 跳砸贴地金波（BossGroundWave）
const HOP_WAVE_VY: float = 15.2
const HOP_WAVE_SPEED_P1: float = 9.2
const HOP_WAVE_SPEED_P2: float = 11.4

# 4) 开盖散热喘息（黄金 X/J 输出窗！节奏收紧至 1.85/1.45s，确保重弹反 18 HP 仍是绝对王牌！）
const COOLING_VENT_DUR_P1: float = 1.85
const COOLING_VENT_DUR_P2: float = 1.45

# 5) 贴地火箭蓄力冲
const GROUND_TELEGRAPH_P1: float = 0.95
const GROUND_TELEGRAPH_P2: float = 0.80
const GROUND_DASH_SPEED_P1: float = 25.0
const GROUND_DASH_SPEED_P2: float = 29.0
const GROUND_COIL_BACK_DIST: float = 1.10

# 兼容旧引用别名
const HEAVY_CHARGE_SPEED_P1: float = GROUND_DASH_SPEED_P1
const HEAVY_CHARGE_SPEED_P2: float = GROUND_DASH_SPEED_P2
const HEAVY_TELEGRAPH_P1: float = GROUND_TELEGRAPH_P1
const HEAVY_TELEGRAPH_P2: float = GROUND_TELEGRAPH_P2

# 6) 空中斜向俯冲重撞
const AERIAL_TELEGRAPH_P1: float = 1.05
const AERIAL_TELEGRAPH_P2: float = 0.88
const AERIAL_DIVE_SPEED_P1: float = 27.0
const AERIAL_DIVE_SPEED_P2: float = 31.0
const AERIAL_LOCK_LEAD: float = 0.35

# 7) 斜上蹿射弹跳冲
const UPWARD_TELEGRAPH_P1: float = 0.90
const UPWARD_TELEGRAPH_P2: float = 0.78
const UPWARD_RICOCHET_SPEED_P1: float = 26.0
const UPWARD_RICOCHET_SPEED_P2: float = 29.0

# 8) 机动大跳换位
const LEAP_VY_MIN: float = 15.0
const LEAP_VY_MAX: float = 18.0
const LEAP_GRAVITY: float = 30.0

# 教学慢镜与铃声提示窗口
const SLOWMO_LEAD_SEC: float = 0.35
const SLOWMO_SCALE: float = 0.35
const SLOWMO_MAX_REAL_SEC: float = 1.25
const FINAL_BELL_LEAD_SEC: float = 0.25

# 弹球狂欢飞行护栏（单波总伤封顶 18 HP，时长 3.0s，2.0s 起阻尼）
const WAVE_DAMAGE_CAP: int = 18
const WAVE_PINBALL_SOURCES: Array[StringName] = [
	&"bumper",
	&"slingshot",
	&"boss_target",
	&"spinner",
	&"drop_target",
	&"mini_bell",
	&"jackpot",
]
const PINBALL_NO_DAMP_UNTIL: float = 2.0
const PINBALL_LINEAR_DAMP: float = 1.5
const PINBALL_DEFAULT_DURATION: float = 3.0
const PINBALL_MAX_DURATION: float = 3.2
const PINBALL_MIN_SPEED: float = 13.0
const PINBALL_MAX_SPEED: float = 32.0

# 38m × 22m 厅内安全物理内界（Boss 底座 y=0，碰撞中心 y=+0.92，半径 1.12m）
const ARENA_MIN_X: float = -17.6
const ARENA_MAX_X: float = 17.6
const ARENA_MIN_Y: float = 0.0
const ARENA_MAX_Y: float = 19.8
const HIT_CENTER_OFFSET_Y: float = 0.92
const PINBALL_RADIUS: float = 1.12

# 高空悬停锚点（宽敞视野，避开星群中心与双钟）
const AERIAL_ANCHOR_CENTERS: Array[Vector3] = [
	Vector3(-14.6, 10.2, 0.0),
	Vector3(14.6, 10.2, 0.0),
	Vector3(-6.2, 10.4, 0.0),
	Vector3(6.2, 10.4, 0.0),
]

# 对外鸭子类型契约（供 EevoPlayer 与场景控制器查询）
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var phase: int = 1
var gravity_ratio: float = 1.0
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

# 弹球狂欢飞行状态 & 可被机关弹射标志（严格对称：仅 B+LB 重钟弹反才会置 true！）
var pinball_timer: float = 0.0
var pinball_duration: float = PINBALL_DEFAULT_DURATION
var pinball_vulnerable: bool = false
var player_launched: bool = false
var wave_damage_dealt: int = 0
var wave_cap_reached: bool = false

# 高机动动作与冒烟测试遥测字段
var current_charge_dir: Vector3 = Vector3.LEFT
var ricochet_bounces_left: int = 0
var last_ground_dash_speed: float = 0.0
var last_aerial_dive_speed: float = 0.0
var last_upward_ricochet_speed: float = 0.0
var last_ground_telegraph_dur: float = 0.0
var last_aerial_telegraph_dur: float = 0.0
var last_upward_telegraph_dur: float = 0.0
var ground_dash_count: int = 0
var aerial_dive_count: int = 0
var upward_ricochet_count: int = 0
var leap_reposition_count: int = 0
var tail_sweep_count: int = 0
var rivet_barrage_count: int = 0
var hop_shockwave_count: int = 0
var cooling_vent_count: int = 0
var last_rivets_fired: int = 0
var last_shockwaves_spawned: int = 0
var action_history: Array[StringName] = []
var last_parry_boss_dir: Vector3 = Vector3.ZERO
var last_parry_player_dir: Vector3 = Vector3.ZERO

var _player_ref: Node3D = null
var _arena_deflectors: Array[Dictionary] = []
var _home_pos: Vector3 = Vector3(8.4, 0.0, 0.0)
var _facing: float = -1.0
var _state_timer: float = 0.0
var _state_duration: float = 1.0
var _anim_time: float = 0.0
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _popup_cd: float = 0.0
var _next_action_idx: int = 0
var _slowmo_real_elapsed: float = 0.0
var _slowmo_applied_this_charge: bool = false
var _bell_rang_this_charge: bool = false
var _mid_whistle_played: bool = false
var _telegraph_start_x: float = 0.0
var _steam_timer: float = 0.0
var _aerial_start_pos: Vector3 = Vector3.ZERO
var _aerial_target_pos: Vector3 = Vector3.ZERO
var _aerial_leap_dur: float = 0.56
var _aerial_dir_locked: bool = false
var _wall_recover_active: bool = false
var _belly_slam_used: bool = false
var _rejected_heavy_vel: Vector3 = Vector3.ZERO
var _trail_timer: float = 0.0
var _stuck_timer: float = 0.0
var _stuck_anchor: Vector3 = Vector3.ZERO
var _rivets_left: int = 0
var _rivet_shot_timer: float = 0.0
var _rivet_total_this_barrage: int = 3
var _hop_wave_spawned: bool = false
var _last_heavy_response: Dictionary = {"preserve_vx": false, "bounce_vy": 11.5, "grant_overcharge": true}

# 几何外壳与超明显蓄力/散热/横扫特效节点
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
var _vent_lid_pivot: Node3D = null
var _vent_core: MeshInstance3D = null
var _sweep_warn_arc: MeshInstance3D = null
var _sweep_warn_mat: StandardMaterial3D = null
var _laser_root: Node3D = null
var _laser_outer: MeshInstance3D = null
var _laser_outer_mat: StandardMaterial3D = null
var _laser_inner: MeshInstance3D = null
var _laser_inner_mat: StandardMaterial3D = null
var _heavy_ring: MeshInstance3D = null
var _pinball_shell: MeshInstance3D = null
var _pinball_shell_ring: MeshInstance3D = null
var _rocket_flame: MeshInstance3D = null
var _hover_flame_l: MeshInstance3D = null
var _hover_flame_r: MeshInstance3D = null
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
	_enter_state(BossState.PATROL, 1.10)


func _exit_tree() -> void:
	_end_tutorial_slowmo()


func set_player_ref(player: Node3D) -> void:
	_player_ref = player


## 注册大厅 4 块斜角导流板碰撞参数，让 Boss 在高速弹飞/斜上蹿射/俯冲时真实按法线折射
func set_arena_deflectors(deflectors: Array[Dictionary]) -> void:
	_arena_deflectors = deflectors


## 对外环境挂钩（D-85 / D-92）：随舱室重力缩放跳落重力（最低保底 0.45 防失重悬停卡空中）
func set_gravity_ratio(ratio: float) -> void:
	gravity_ratio = clampf(ratio, 0.0, 2.5)


func _effective_leap_gravity() -> float:
	return LEAP_GRAVITY * maxf(0.45, gravity_ratio)


## 开场无害亮相：喷两口白汽并闪一下车灯，提示玩家主战目标
func play_intro_demo() -> void:
	if is_defeated:
		return
	_spawn_steam_puff(global_position + Vector3(-0.6, 1.4, 0.35))
	_spawn_steam_puff(global_position + Vector3(0.4, 1.2, 0.35))
	_hurt_flash_timer = 0.22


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


## 组装赤铜滚筒兽 + 散热掀盖与金弱点核 + 黄光横扫弧 + 双层红金激光 + 火箭尾焰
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
	_chassis_mat.albedo_color = Color(0.76, 0.31, 0.16)
	_chassis_mat.metallic = 0.58
	_chassis_mat.roughness = 0.36

	_dome_mat = StandardMaterial3D.new()
	_dome_mat.albedo_color = Color(0.92, 0.42, 0.18)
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

	# 3. 背部散热掀盖与金色弱点核心（COOLING_VENT 时掀开冒白汽并爆金光！）
	_vent_lid_pivot = Node3D.new()
	_vent_lid_pivot.name = "SmoothCopperCapPivot"
	_vent_lid_pivot.position = Vector3(-0.78, 0.30, 0.0)
	_body_pivot.add_child(_vent_lid_pivot)

	var cap := MeshInstance3D.new()
	cap.name = "SmoothCopperCap"
	var cap_sph := SphereMesh.new()
	cap_sph.radius = 1.08
	cap_sph.height = 0.82
	cap_sph.is_hemisphere = true
	cap.mesh = cap_sph
	cap.scale = Vector3(1.05, 1.0, 0.82)
	cap.position = Vector3(0.74, 0.0, 0.0)
	cap.set_surface_override_material(0, _dome_mat)
	_vent_lid_pivot.add_child(cap)

	_vent_core = MeshInstance3D.new()
	_vent_core.name = "CoolingWeakCore"
	var core_sph := SphereMesh.new()
	core_sph.radius = 0.56
	core_sph.height = 0.82
	_vent_core.mesh = core_sph
	_vent_core.position = Vector3(-0.08, 0.42, 0.0)
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.94, 0.44)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.84, 0.22)
	core_mat.emission_energy_multiplier = 3.6
	_vent_core.set_surface_override_material(0, core_mat)
	_vent_core.visible = false
	_body_pivot.add_child(_vent_core)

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

	# 7. 背侧短铜烟囱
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

	# 11. 橙红火箭推进尾焰
	var flame_mat := StandardMaterial3D.new()
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color(1.0, 0.56, 0.14, 0.90)

	_rocket_flame = MeshInstance3D.new()
	var rf_cone := CylinderMesh.new()
	rf_cone.top_radius = 0.0
	rf_cone.bottom_radius = 0.56
	rf_cone.height = 1.95
	rf_cone.radial_segments = 16
	_rocket_flame.mesh = rf_cone
	_rocket_flame.rotation.z = deg_to_rad(90.0)
	_rocket_flame.position = Vector3(-2.1, -0.08, 0.0)
	_rocket_flame.set_surface_override_material(0, flame_mat)
	_rocket_flame.visible = false
	_body_pivot.add_child(_rocket_flame)

	# 12. 空中悬停托举推进火焰
	var hover_cone := CylinderMesh.new()
	hover_cone.top_radius = 0.34
	hover_cone.bottom_radius = 0.0
	hover_cone.height = 1.25
	hover_cone.radial_segments = 12
	_hover_flame_l = MeshInstance3D.new()
	_hover_flame_l.mesh = hover_cone
	_hover_flame_l.position = Vector3(-0.68, -1.25, 0.0)
	_hover_flame_l.set_surface_override_material(0, flame_mat)
	_hover_flame_l.visible = false
	_body_pivot.add_child(_hover_flame_l)
	_hover_flame_r = MeshInstance3D.new()
	_hover_flame_r.mesh = hover_cone
	_hover_flame_r.position = Vector3(0.68, -1.25, 0.0)
	_hover_flame_r.set_surface_override_material(0, flame_mat)
	_hover_flame_r.visible = false
	_body_pivot.add_child(_hover_flame_r)

	# 13. 轻型甩尾/前铲扫击黄光警示弧（长度对齐 3.21m 轻弹反判定半径，看见黄光就能稳弹反！）
	_sweep_warn_arc = MeshInstance3D.new()
	_sweep_warn_arc.name = "LightSweepWarnArc"
	var sw_box := BoxMesh.new()
	sw_box.size = Vector3(2.4, 0.85, 0.14)
	_sweep_warn_arc.mesh = sw_box
	_sweep_warn_arc.position = Vector3(1.85, -0.10, 0.35)
	_sweep_warn_mat = StandardMaterial3D.new()
	_sweep_warn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sweep_warn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sweep_warn_mat.albedo_color = Color(1.0, 0.90, 0.28, 0.82)
	_sweep_warn_arc.set_surface_override_material(0, _sweep_warn_mat)
	_sweep_warn_arc.visible = false
	_body_pivot.add_child(_sweep_warn_arc)

	# 14. 双层红金激光瞄准线（随蓄力收束闪烁，支持水平与任意斜角！）
	_laser_root = Node3D.new()
	_laser_root.name = "DualLaserTelegraph"
	_laser_root.top_level = true
	_laser_root.visible = false
	add_child(_laser_root)

	_laser_outer = MeshInstance3D.new()
	var lo_mesh := BoxMesh.new()
	lo_mesh.size = Vector3(26.0, 0.38, 0.08)
	_laser_outer.mesh = lo_mesh
	_laser_outer.position = Vector3(13.0, 0.0, 0.25)
	_laser_outer_mat = StandardMaterial3D.new()
	_laser_outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_outer_mat.albedo_color = Color(1.0, 0.24, 0.10, 0.56)
	_laser_outer.set_surface_override_material(0, _laser_outer_mat)
	_laser_root.add_child(_laser_outer)

	_laser_inner = MeshInstance3D.new()
	var li_mesh := BoxMesh.new()
	li_mesh.size = Vector3(26.0, 0.11, 0.10)
	_laser_inner.mesh = li_mesh
	_laser_inner.position = Vector3(13.0, 0.0, 0.32)
	_laser_inner_mat = StandardMaterial3D.new()
	_laser_inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_inner_mat.albedo_color = Color(1.0, 0.90, 0.32, 0.96)
	_laser_inner.set_surface_override_material(0, _laser_inner_mat)
	_laser_root.add_child(_laser_inner)

	# 15. 重袭红金警示环
	_heavy_ring = MeshInstance3D.new()
	_heavy_ring.name = "HeavyWarningRing"
	var hr_mesh := TorusMesh.new()
	hr_mesh.inner_radius = 1.48
	hr_mesh.outer_radius = 1.76
	hr_mesh.rings = 32
	hr_mesh.ring_segments = 10
	_heavy_ring.mesh = hr_mesh
	_heavy_ring.rotation.x = deg_to_rad(90.0)
	var hr_mat := StandardMaterial3D.new()
	hr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hr_mat.albedo_color = Color(1.0, 0.42, 0.14, 0.92)
	_heavy_ring.set_surface_override_material(0, hr_mat)
	_heavy_ring.visible = false
	_body_pivot.add_child(_heavy_ring)

	# 15b. 可被弹射态专属醒目亮青白+旋转金环护圈
	_pinball_shell = MeshInstance3D.new()
	_pinball_shell.name = "PinballVulnerableShell"
	var ps_sph := SphereMesh.new()
	ps_sph.radius = 1.48
	ps_sph.height = 2.96
	ps_sph.radial_segments = 24
	ps_sph.rings = 14
	_pinball_shell.mesh = ps_sph
	var ps_mat := StandardMaterial3D.new()
	ps_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ps_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ps_mat.albedo_color = Color(0.38, 0.96, 1.0, 0.24)
	_pinball_shell.set_surface_override_material(0, ps_mat)
	_pinball_shell.visible = false
	_body_pivot.add_child(_pinball_shell)

	_pinball_shell_ring = MeshInstance3D.new()
	_pinball_shell_ring.name = "PinballVulnerableRing"
	var pr_torus := TorusMesh.new()
	pr_torus.inner_radius = 1.46
	pr_torus.outer_radius = 1.72
	pr_torus.rings = 32
	pr_torus.ring_segments = 10
	_pinball_shell_ring.mesh = pr_torus
	_pinball_shell_ring.rotation.x = deg_to_rad(90.0)
	var pr_mat := StandardMaterial3D.new()
	pr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pr_mat.albedo_color = Color(1.0, 0.94, 0.36, 0.95)
	_pinball_shell_ring.set_surface_override_material(0, pr_mat)
	_pinball_shell_ring.visible = false
	_body_pivot.add_child(_pinball_shell_ring)

	# 16. 头顶情境提示（[B+LB] / [LB] / [X/J 连斩!]）
	_prompt_label = Label3D.new()
	_prompt_label.text = "[B+LB]"
	_prompt_label.font_size = 54
	_prompt_label.pixel_size = 0.014
	_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt_label.no_depth_test = true
	_prompt_label.outline_size = 10
	_prompt_label.outline_modulate = Color(0.06, 0.05, 0.08, 0.96)
	_prompt_label.modulate = Color(1.0, 0.84, 0.24)
	if _sys_font != null:
		_prompt_label.font = _sys_font
	_prompt_label.position = Vector3(0.0, 2.85, 0.6)
	_prompt_label.visible = false
	add_child(_prompt_label)

	# 17. 击败提示飘字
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


func is_in_high_speed_attack() -> bool:
	return (
		state == BossState.PINBALL_FLIGHT
		or state == BossState.HEAVY_CHARGE
		or state == BossState.AERIAL_DIVE
		or state == BossState.UPWARD_RICOCHET
	)


## 只有玩家 B+LB 重钟弹反击飞后，Boss 才进入「可被机关弹射态」
func is_pinball_vulnerable() -> bool:
	return pinball_vulnerable and state == BossState.PINBALL_FLIGHT and not is_defeated and not permanently_defeated


func is_player_launched() -> bool:
	return is_pinball_vulnerable()


## Boss 主动冲刺/跳砸态：沿途穿过场内所有弹球机关绝不被打断！
func is_in_active_dash() -> bool:
	if _wall_recover_active:
		return false
	return (
		state == BossState.HEAVY_CHARGE
		or state == BossState.AERIAL_DIVE
		or state == BossState.UPWARD_RICOCHET
	)


func spawn_wave_popup(text: String, color: Color) -> void:
	_spawn_boss_popup(text, color)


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
		BossState.PATROL: return "巡航走位（X/J 可打）"
		BossState.LEAP_REPOSITION: return "高抛大跳换位！"
		BossState.TAIL_SWEEP_TELEGRAPH: return "黄光甩尾预警！轻 LB 0耗弹反"
		BossState.TAIL_SWEEP_ACTIVE: return "甩尾横扫！[轻 LB]"
		BossState.HOP_SHOCKWAVE: return "跳砸贴地金波！跳起下劈"
		BossState.COOLING_VENT: return "开盖散热！安全 X/J 连斩！"
		BossState.HEAVY_TELEGRAPH: return "贴地火箭蓄力！准备 [B+LB]"
		BossState.HEAVY_CHARGE: return "贴地火箭爆冲！[B+LB] 顶回"
		BossState.AERIAL_LEAP: return "跃升抢制高点！"
		BossState.AERIAL_TELEGRAPH: return "高空瞄准锁定！准备 [B+LB]"
		BossState.AERIAL_DIVE: return "斜向俯冲重撞！[B+LB] 反炸"
		BossState.UPWARD_TELEGRAPH: return "斜上蹿射蓄力！准备 [B+LB]"
		BossState.UPWARD_RICOCHET: return "斜上蹿射弹跳！"
		BossState.RIVET_TELEGRAPH: return "烟囱蓄火"
		BossState.RIVET_FIRE: return "扇形火星弹（LB 吞弹真时停！）"
		BossState.PINBALL_FLIGHT: return "可弹射狂欢态！（撞满 18 HP）" if pinball_vulnerable else "失衡弹跳"
		BossState.STUN_FLIPPED: return "震晕掀翻！X/J 连斩 / B/F 5伤"
		BossState.PHASE_TRANSITION: return "P2 暴走换旗！"
		BossState.DEFEATED: return "试航合格（R 重打）"
	return ""


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_popup_cd = maxf(0.0, _popup_cd - delta)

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
		BossState.LEAP_REPOSITION:
			_process_leap_reposition(delta)
		BossState.TAIL_SWEEP_TELEGRAPH:
			_process_tail_sweep_telegraph(delta)
		BossState.TAIL_SWEEP_ACTIVE:
			_process_tail_sweep_active(delta)
		BossState.HOP_SHOCKWAVE:
			_process_hop_shockwave(delta)
		BossState.COOLING_VENT:
			_process_cooling_vent(delta)
		BossState.HEAVY_TELEGRAPH:
			_process_heavy_telegraph(delta)
		BossState.HEAVY_CHARGE:
			_process_heavy_charge(delta)
		BossState.AERIAL_LEAP:
			_process_aerial_leap(delta)
		BossState.AERIAL_TELEGRAPH:
			_process_aerial_telegraph(delta)
		BossState.AERIAL_DIVE:
			_process_aerial_dive(delta)
		BossState.UPWARD_TELEGRAPH:
			_process_upward_telegraph(delta)
		BossState.UPWARD_RICOCHET:
			_process_upward_ricochet(delta)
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
	_state_duration = maxf(0.01, timer)
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	_wall_recover_active = false
	var in_any_heavy_warn: bool = (
		next == BossState.HEAVY_TELEGRAPH
		or next == BossState.HEAVY_CHARGE
		or next == BossState.AERIAL_TELEGRAPH
		or next == BossState.AERIAL_DIVE
		or next == BossState.UPWARD_TELEGRAPH
		or next == BossState.UPWARD_RICOCHET
	)
	if not in_any_heavy_warn:
		_end_tutorial_slowmo()
	if next == BossState.STUN_FLIPPED or next == BossState.COOLING_VENT:
		_belly_slam_used = false
	if next == BossState.STUN_FLIPPED:
		stun_timer = maxf(stun_timer, timer)
	elif next == BossState.COOLING_VENT:
		# 散热喘息期间无接触伤害、不可误弹反，方便玩家贴身安全 X/J 连斩或 B/F 5 伤
		stun_timer = maxf(0.01, timer)
	elif next != BossState.PINBALL_FLIGHT:
		stun_timer = 0.0
	if next == BossState.PINBALL_FLIGHT:
		_stuck_timer = 0.0
		_stuck_anchor = global_position
	else:
		pinball_vulnerable = false
		player_launched = false


func _process_patrol(delta: float) -> void:
	global_position.y = move_toward(global_position.y, 0.0, 22.0 * delta)
	_face_player()
	var target_x: float = clampf(-_facing * 7.2, -13.5, 13.5)
	var patrol_spd: float = 6.8 if phase == 1 else 8.4
	var prev_x: float = global_position.x
	global_position.x = move_toward(global_position.x, target_x, patrol_spd * delta)
	velocity = Vector3((global_position.x - prev_x) / maxf(0.001, delta), 0.0, 0.0)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_pick_next_attack()


## 12 拍多样化节奏循环：每 3 招非重冲周旋 → 1 招高潮重冲（占比 25%，绝不连出！）
func _pick_next_attack() -> StringName:
	_face_player()
	var move_name: StringName = MOVE_CYCLE[_next_action_idx % MOVE_CYCLE.size()]
	_next_action_idx += 1
	action_history.append(move_name)
	match move_name:
		&"TAIL_SWEEP_LIGHT":
			_start_tail_sweep_telegraph()
		&"RIVET_BARRAGE":
			_start_rivet_telegraph()
		&"COOLING_VENT":
			_start_cooling_vent()
		&"HOP_SHOCKWAVE":
			_start_hop_shockwave()
		&"GROUND_DASH":
			_start_heavy_telegraph()
		&"AERIAL_DIVE":
			_start_aerial_dive_sequence()
		&"UPWARD_RICOCHET":
			_start_upward_ricochet_telegraph()
		&"LEAP_REPOSITION":
			_start_leap_reposition()
	return move_name


## ── 1) 轻型前铲/甩尾横扫（&"light"，整个黄光预警 + 横扫全程可被 0 耗蓝轻 LB 弹反震晕 1.1s！）──
func _start_tail_sweep_telegraph() -> void:
	_face_player()
	tail_sweep_count += 1
	var dur: float = TAIL_SWEEP_TELEGRAPH_P1 if phase == 1 else TAIL_SWEEP_TELEGRAPH_P2
	_enter_state(BossState.TAIL_SWEEP_TELEGRAPH, dur)
	attack_weight = &"light"
	is_parryable = true
	is_telegraphing = true
	velocity = Vector3.ZERO
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
	boss_feedback.emit("黄光轻扫！0 耗蓝轻 LB 直接弹反震晕（或跳起反打）", Color(1.0, 0.90, 0.30))


func _process_tail_sweep_telegraph(delta: float) -> void:
	_state_timer -= delta
	attack_weight = &"light"
	is_parryable = true
	is_telegraphing = true
	global_position.y = move_toward(global_position.y, 0.0, 18.0 * delta)
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		_enter_state(BossState.TAIL_SWEEP_ACTIVE, TAIL_SWEEP_ACTIVE_DUR)
		attack_weight = &"light"
		is_parryable = true
		is_telegraphing = true
		velocity = Vector3(_facing * TAIL_SWEEP_SPEED, 0.0, 0.0)
		if audio_chime != null:
			audio_chime.play_whip_slash()


func _process_tail_sweep_active(delta: float) -> void:
	_state_timer -= delta
	attack_weight = &"light"
	is_parryable = true
	is_telegraphing = true
	global_position.x = clampf(global_position.x + velocity.x * delta, ARENA_MIN_X, ARENA_MAX_X)
	global_position.y = move_toward(global_position.y, 0.0, 18.0 * delta)
	if _state_timer <= 0.0:
		velocity = Vector3.ZERO
		_enter_state(BossState.PATROL, 0.48 if phase == 1 else 0.38)


## ── 2) 扇形火星铆钉弹幕（3/4 颗慢中速火星弹，全带 can_swallow = true！）──
func _start_rivet_telegraph() -> void:
	_face_player()
	rivet_barrage_count += 1
	_rivet_total_this_barrage = RIVET_COUNT_P1 if phase == 1 else RIVET_COUNT_P2
	_rivets_left = _rivet_total_this_barrage
	_rivet_shot_timer = 0.0
	_enter_state(BossState.RIVET_TELEGRAPH, RIVET_TELEGRAPH_DUR)
	attack_weight = &"light"
	velocity = Vector3.ZERO
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
	boss_feedback.emit("扇形火星弹！快用 0 耗 LB 吞弹真时停狙击！", Color(1.0, 0.72, 0.34))


func _process_rivet_telegraph(delta: float) -> void:
	_state_timer -= delta
	global_position.y = move_toward(global_position.y, 0.0, 18.0 * delta)
	if _state_timer <= 0.0:
		_enter_state(BossState.RIVET_FIRE, float(_rivet_total_this_barrage) * RIVET_INTERVAL + 0.32)
		_rivet_shot_timer = 0.0
		last_rivets_fired = 0


func _process_rivet_fire(delta: float) -> void:
	_state_timer -= delta
	global_position.y = move_toward(global_position.y, 0.0, 18.0 * delta)
	velocity = Vector3.ZERO
	if _rivets_left > 0:
		_rivet_shot_timer -= delta
		if _rivet_shot_timer <= 0.0:
			_rivet_shot_timer = RIVET_INTERVAL
			var shot_idx: int = _rivet_total_this_barrage - _rivets_left
			_fire_barrage_rivet(shot_idx, _rivet_total_this_barrage)
			_rivets_left -= 1
	if _state_timer <= 0.0 and _rivets_left <= 0:
		_enter_state(BossState.PATROL, 0.56 if phase == 1 else 0.42)


func _fire_barrage_rivet(idx: int, total: int) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	last_rivets_fired += 1
	var proj := EnemyProjectile.new()
	proj.name = "BossLightRivet_%d" % idx
	proj.owner_enemy = self
	proj.can_swallow = true

	var shape := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.32
	shape.shape = sph
	proj.add_child(shape)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var mesh := SphereMesh.new()
	mesh.radius = 0.32
	mesh.height = 0.64
	orb.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.56, 0.22)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.33, 0.12)
	mat.emission_energy_multiplier = 2.6
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	# 水平平飞且错层分布在 y = 0.90 ~ 1.25（站立/略跳高度），任何距离都能稳稳按 LB 吞弹真时停！
	var height_t: float = 0.5 if total <= 1 else float(idx) / float(total - 1)
	var spawn_y: float = global_position.y + lerpf(0.90, 1.25, height_t)
	var dir := Vector3(_facing, 0.0, 0.0)

	parent_node.add_child(proj)
	proj.global_position = Vector3(global_position.x + _facing * 1.25, spawn_y, 0.0)
	proj.velocity = dir * RIVET_SPEED
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()


## ── 3) 跳砸 + 贴地金波（BossGroundWave · 可跳躲或空中 X/J 下劈 pogo！）──
func _start_hop_shockwave() -> void:
	hop_shockwave_count += 1
	_hop_wave_spawned = false
	var dest_x: float = clampf(global_position.x + _facing * 3.8, -14.0, 14.0)
	if _player_ref != null and is_instance_valid(_player_ref):
		var toward_p: float = clampf(_player_ref.global_position.x - _facing * 2.6, -14.0, 14.0)
		dest_x = clampf(lerpf(global_position.x, toward_p, 0.65), -14.0, 14.0)
	var vy: float = HOP_WAVE_VY
	var air_time: float = (2.0 * vy) / _effective_leap_gravity()
	var vx: float = clampf((dest_x - global_position.x) / maxf(0.25, air_time), -13.0, 13.0)
	_enter_state(BossState.HOP_SHOCKWAVE, air_time + 0.55)
	velocity = Vector3(vx, vy, 0.0)
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	boss_feedback.emit("跳砸贴地金波！跳起越波 / 空中下劈 X/J pogo！", Color(1.0, 0.80, 0.30))


func _process_hop_shockwave(delta: float) -> void:
	if not _hop_wave_spawned:
		velocity.y -= _effective_leap_gravity() * delta
		global_position += velocity * delta
		global_position.x = clampf(global_position.x, ARENA_MIN_X, ARENA_MAX_X)
		if global_position.y <= ARENA_MIN_Y and velocity.y <= 0.0:
			global_position.y = ARENA_MIN_Y
			velocity = Vector3.ZERO
			_hop_wave_spawned = true
			_spawn_ground_waves()
			_state_timer = 0.44 if phase == 1 else 0.34
	else:
		_state_timer -= delta
		if _state_timer <= 0.0:
			_enter_state(BossState.PATROL, 0.40 if phase == 1 else 0.30)


func _spawn_ground_waves() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var wave_spd: float = HOP_WAVE_SPEED_P1 if phase == 1 else HOP_WAVE_SPEED_P2
	last_shockwaves_spawned = 0
	for dir_x in [-1.0, 1.0]:
		var wave := BossGroundWave.new()
		wave.name = "BossGroundWave_%s" % ("L" if dir_x < 0.0 else "R")
		parent_node.add_child(wave)
		wave.global_position = Vector3(global_position.x + dir_x * 1.1, 0.0, 0.0)
		wave.setup_wave(dir_x, wave_spd, self, -17.8, 17.8)
		last_shockwaves_spawned += 1
	camera_shake_requested.emit(0.30, 0.18)
	if audio_chime != null:
		audio_chime.play_beetle_ear_slam()
	_spawn_wall_sparks(global_position + Vector3(0.0, 0.2, 0.25))


## ── 4) 开盖散热喘息（黄金 X/J 输出窗！每刀 2 HP · 限 1 次 B/F 5 HP！）──
func _start_cooling_vent() -> void:
	cooling_vent_count += 1
	var dur: float = COOLING_VENT_DUR_P1 if phase == 1 else COOLING_VENT_DUR_P2
	_enter_state(BossState.COOLING_VENT, dur)
	velocity = Vector3.ZERO
	_steam_timer = 0.0
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
	boss_feedback.emit("Boss 开盖散热喘息！快用 X/J 疯狂连斩（每刀 2 HP）或 B/F 5 伤！", Color(1.0, 0.92, 0.34))


func _process_cooling_vent(delta: float) -> void:
	_state_timer -= delta
	stun_timer = maxf(0.01, _state_timer)
	global_position.y = move_toward(global_position.y, 0.0, 18.0 * delta)
	velocity = Vector3.ZERO
	_steam_timer -= delta
	if _steam_timer <= 0.0:
		_steam_timer = 0.13
		_spawn_steam_puff(global_position + Vector3(0.0, 1.85, 0.22))
	if _state_timer <= 0.0:
		_enter_state(BossState.PATROL, 0.44 if phase == 1 else 0.34)


## ── 5) 贴地火箭蓄力冲（后蹲 + 双层激光 + 最后 0.25s 叮铃）──
func _start_heavy_telegraph() -> void:
	_face_player()
	heavy_charges_started += 1
	ground_dash_count += 1
	_slowmo_applied_this_charge = false
	_bell_rang_this_charge = false
	_mid_whistle_played = false
	_telegraph_start_x = global_position.x
	_steam_timer = 0.0
	current_charge_dir = Vector3(_facing, 0.0, 0.0)
	var dur: float = GROUND_TELEGRAPH_P1 if phase == 1 else GROUND_TELEGRAPH_P2
	last_ground_telegraph_dur = dur
	_enter_state(BossState.HEAVY_TELEGRAPH, dur)
	attack_weight = &"heavy"
	velocity = Vector3.ZERO
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
	boss_feedback.emit("贴地蓄力！高潮重冲预警 → 准备 [B+LB] 狂欢爆弹！", Color(1.0, 0.62, 0.22))


func _process_heavy_telegraph(delta: float) -> void:
	_state_timer -= delta
	var progress: float = clampf(1.0 - (_state_timer / _state_duration), 0.0, 1.0)
	attack_weight = &"heavy"
	global_position.y = move_toward(global_position.y, 0.0, 18.0 * delta)
	var coil_x: float = _telegraph_start_x - _facing * GROUND_COIL_BACK_DIST * ease(progress, 0.55)
	global_position.x = clampf(coil_x, ARENA_MIN_X, ARENA_MAX_X)
	current_charge_dir = Vector3(_facing, 0.0, 0.0)
	_tick_telegraph_cues(delta, progress)

	if _state_timer <= 0.0:
		var spd: float = GROUND_DASH_SPEED_P1 if phase == 1 else GROUND_DASH_SPEED_P2
		last_ground_dash_speed = spd
		_enter_state(BossState.HEAVY_CHARGE, 1.65)
		attack_weight = &"heavy"
		is_parryable = true
		velocity = Vector3(_facing * spd, 0.0, 0.0)
		_trail_timer = 0.0
		camera_shake_requested.emit(0.18, 0.12)
		if heavy_charges_started <= 2 and not has_succeeded_heavy_parry_once and not is_tutorial_slowmo_active:
			_begin_tutorial_slowmo()


func _process_heavy_charge(delta: float) -> void:
	if _wall_recover_active:
		velocity.y -= _effective_leap_gravity() * delta
		global_position += velocity * delta
		if global_position.y <= ARENA_MIN_Y:
			global_position.y = ARENA_MIN_Y
			velocity = Vector3.ZERO
			_enter_state(BossState.PATROL, 0.52 if phase == 1 else 0.40)
		return

	var spd: float = GROUND_DASH_SPEED_P1 if phase == 1 else GROUND_DASH_SPEED_P2
	velocity = Vector3(_facing * spd, 0.0, 0.0)
	attack_weight = &"heavy"
	is_parryable = true
	var hit_wall: bool = _move_boss_substeps(delta, false)
	global_position.y = maxf(ARENA_MIN_Y, global_position.y)

	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.025
		_spawn_spark_trail(Color(1.0, 0.36, 0.12, 0.85), 0.42)

	_state_timer -= delta
	if hit_wall or global_position.x <= ARENA_MIN_X + 0.05 or global_position.x >= ARENA_MAX_X - 0.05 or _state_timer <= 0.0:
		global_position.x = clampf(global_position.x, ARENA_MIN_X, ARENA_MAX_X)
		_end_tutorial_slowmo()
		_wall_recover_active = true
		attack_weight = &"light"
		is_parryable = false
		velocity = Vector3(-_facing * 9.5, 5.5, 0.0)
		_spawn_wall_sparks(get_hit_center() + Vector3(_facing * 1.1, 0.0, 0.2))
		camera_shake_requested.emit(0.24, 0.14)
		if audio_chime != null:
			audio_chime.play_iron_clang()


## ── 6) 空中斜向俯冲重撞（高空悬停瞄准 + 最后 0.35s 锁角 + 27/31 m/s 斜冲）──
func _start_aerial_dive_sequence() -> void:
	aerial_dive_count += 1
	heavy_charges_started += 1
	_slowmo_applied_this_charge = false
	_bell_rang_this_charge = false
	_mid_whistle_played = false
	_aerial_dir_locked = false
	_aerial_start_pos = global_position
	var best_anchor: Vector3 = AERIAL_ANCHOR_CENTERS[0]
	var p_pos: Vector3 = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else Vector3.ZERO
	var best_score: float = -1.0
	for a in AERIAL_ANCHOR_CENTERS:
		var dx: float = absf(a.x - p_pos.x)
		var score: float = dx if dx >= 6.0 and dx <= 22.0 else (dx * 0.45)
		if absf(a.x - global_position.x) < 2.0:
			score *= 0.65
		if score > best_score:
			best_score = score
			best_anchor = a
	_aerial_target_pos = Vector3(best_anchor.x, best_anchor.y - HIT_CENTER_OFFSET_Y, 0.0)
	_aerial_leap_dur = 0.56 if phase == 1 else 0.46
	_enter_state(BossState.AERIAL_LEAP, _aerial_leap_dur)
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
	boss_feedback.emit("Boss 腾空抢制高点！留意斜向激光俯冲！", Color(1.0, 0.66, 0.24))


func _process_aerial_leap(delta: float) -> void:
	_state_timer -= delta
	var t: float = clampf(1.0 - (_state_timer / _aerial_leap_dur), 0.0, 1.0)
	var arc_y: float = sin(t * PI) * 1.8
	var next_pos: Vector3 = _aerial_start_pos.lerp(_aerial_target_pos, ease(t, 0.65))
	next_pos.y = clampf(next_pos.y + arc_y, ARENA_MIN_Y, ARENA_MAX_Y)
	velocity = (next_pos - global_position) / maxf(0.001, delta)
	global_position = next_pos
	_face_player()
	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.045
		_spawn_steam_puff(global_position + Vector3(0.0, 0.2, 0.0))

	if _state_timer <= 0.0:
		var dur: float = AERIAL_TELEGRAPH_P1 if phase == 1 else AERIAL_TELEGRAPH_P2
		last_aerial_telegraph_dur = dur
		_steam_timer = 0.0
		_aerial_dir_locked = false
		_aim_at_player_from_air()
		_enter_state(BossState.AERIAL_TELEGRAPH, dur)
		attack_weight = &"heavy"
		velocity = Vector3.ZERO
		if audio_chime != null:
			audio_chime.play_beetle_steam_chug()


func _aim_at_player_from_air() -> void:
	var target := Vector3(0.0, 0.8, 0.0)
	if _player_ref != null and is_instance_valid(_player_ref):
		target = _player_ref.global_position
	var d: Vector3 = target - get_hit_center()
	d.z = 0.0
	if d.length_squared() < 0.04:
		d = Vector3(-signf(global_position.x) if absf(global_position.x) > 0.5 else -1.0, -0.8, 0.0)
	d = d.normalized()
	if d.y > -0.25:
		d.y = -0.35
		d = d.normalized()
	current_charge_dir = d
	_facing = 1.0 if d.x >= 0.0 else -1.0


func _process_aerial_telegraph(delta: float) -> void:
	_state_timer -= delta
	var progress: float = clampf(1.0 - (_state_timer / _state_duration), 0.0, 1.0)
	attack_weight = &"heavy"
	velocity = Vector3.ZERO
	global_position = _aerial_target_pos + Vector3(0.0, sin(_anim_time * 18.0) * 0.10, 0.0)
	if _state_timer > AERIAL_LOCK_LEAD and not _aerial_dir_locked:
		_aim_at_player_from_air()
	else:
		_aerial_dir_locked = true
	_tick_telegraph_cues(delta, progress)

	if _state_timer <= 0.0:
		var spd: float = AERIAL_DIVE_SPEED_P1 if phase == 1 else AERIAL_DIVE_SPEED_P2
		last_aerial_dive_speed = spd
		_enter_state(BossState.AERIAL_DIVE, 1.45)
		attack_weight = &"heavy"
		is_parryable = true
		velocity = current_charge_dir.normalized() * spd
		_trail_timer = 0.0
		camera_shake_requested.emit(0.20, 0.12)
		if heavy_charges_started <= 2 and not has_succeeded_heavy_parry_once and not is_tutorial_slowmo_active:
			_begin_tutorial_slowmo()


func _process_aerial_dive(delta: float) -> void:
	if _wall_recover_active:
		velocity.y -= _effective_leap_gravity() * delta
		global_position += velocity * delta
		global_position.x = clampf(global_position.x, ARENA_MIN_X, ARENA_MAX_X)
		if global_position.y <= ARENA_MIN_Y:
			global_position.y = ARENA_MIN_Y
			velocity = Vector3.ZERO
			_enter_state(BossState.PATROL, 0.48 if phase == 1 else 0.36)
		return

	attack_weight = &"heavy"
	is_parryable = true
	var hit_surface: bool = _move_boss_substeps(delta, false)
	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.022
		_spawn_spark_trail(Color(1.0, 0.46, 0.10, 0.88), 0.44)

	_state_timer -= delta
	if hit_surface or global_position.y <= ARENA_MIN_Y + 0.05 or _state_timer <= 0.0:
		_end_tutorial_slowmo()
		_wall_recover_active = true
		attack_weight = &"light"
		is_parryable = false
		global_position.y = maxf(ARENA_MIN_Y, global_position.y)
		velocity = Vector3(-current_charge_dir.x * 7.5, 9.5, 0.0)
		_spawn_wall_sparks(get_hit_center() + current_charge_dir * 0.9)
		camera_shake_requested.emit(0.30, 0.18)
		if audio_chime != null:
			audio_chime.play_iron_clang()


## ── 7) 斜上蹿射弹跳冲（38°~52° 激光 + 26/29 m/s + 真实反弹 1 次）──
func _start_upward_ricochet_telegraph() -> void:
	upward_ricochet_count += 1
	heavy_charges_started += 1
	_slowmo_applied_this_charge = false
	_bell_rang_this_charge = false
	_mid_whistle_played = false
	_telegraph_start_x = global_position.x
	_steam_timer = 0.0
	var aim_sign: float = 1.0 if global_position.x <= 0.0 else -1.0
	if absf(global_position.x) < 2.0 and _player_ref != null:
		aim_sign = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
	var elev_deg: float = randf_range(38.0, 52.0)
	var rad: float = deg_to_rad(elev_deg)
	current_charge_dir = Vector3(aim_sign * cos(rad), sin(rad), 0.0).normalized()
	_facing = aim_sign
	var dur: float = UPWARD_TELEGRAPH_P1 if phase == 1 else UPWARD_TELEGRAPH_P2
	last_upward_telegraph_dur = dur
	_enter_state(BossState.UPWARD_TELEGRAPH, dur)
	attack_weight = &"heavy"
	velocity = Vector3.ZERO
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
	boss_feedback.emit("斜上蹿射蓄力！Boss 即将轰向拱顶反弹折冲！", Color(1.0, 0.72, 0.24))


func _process_upward_telegraph(delta: float) -> void:
	_state_timer -= delta
	var progress: float = clampf(1.0 - (_state_timer / _state_duration), 0.0, 1.0)
	attack_weight = &"heavy"
	global_position.y = move_toward(global_position.y, 0.0, 18.0 * delta)
	global_position.x = clampf(_telegraph_start_x - _facing * 0.75 * ease(progress, 0.55), ARENA_MIN_X, ARENA_MAX_X)
	_tick_telegraph_cues(delta, progress)

	if _state_timer <= 0.0:
		var spd: float = UPWARD_RICOCHET_SPEED_P1 if phase == 1 else UPWARD_RICOCHET_SPEED_P2
		last_upward_ricochet_speed = spd
		ricochet_bounces_left = 1
		_enter_state(BossState.UPWARD_RICOCHET, 1.85)
		attack_weight = &"heavy"
		is_parryable = true
		velocity = current_charge_dir.normalized() * spd
		_trail_timer = 0.0
		camera_shake_requested.emit(0.20, 0.12)
		if heavy_charges_started <= 2 and not has_succeeded_heavy_parry_once and not is_tutorial_slowmo_active:
			_begin_tutorial_slowmo()


func _process_upward_ricochet(delta: float) -> void:
	if _wall_recover_active:
		velocity.y -= _effective_leap_gravity() * delta
		global_position += velocity * delta
		global_position.x = clampf(global_position.x, ARENA_MIN_X, ARENA_MAX_X)
		if global_position.y <= ARENA_MIN_Y:
			global_position.y = ARENA_MIN_Y
			velocity = Vector3.ZERO
			_enter_state(BossState.PATROL, 0.48 if phase == 1 else 0.36)
		return

	attack_weight = &"heavy"
	is_parryable = true
	var spd: float = UPWARD_RICOCHET_SPEED_P1 if phase == 1 else UPWARD_RICOCHET_SPEED_P2
	var hit_surface: bool = _move_boss_substeps(delta, true)
	if hit_surface:
		_spawn_wall_sparks(get_hit_center() + Vector3(0.0, 0.6, 0.2))
		if ricochet_bounces_left > 0:
			ricochet_bounces_left -= 1
			velocity = velocity.normalized() * spd
			current_charge_dir = velocity.normalized()
			_facing = 1.0 if velocity.x >= 0.0 else -1.0
			camera_shake_requested.emit(0.24, 0.12)
			if audio_chime != null:
				audio_chime.play_bounce_boing()
		else:
			_end_tutorial_slowmo()
			_wall_recover_active = true
			attack_weight = &"light"
			is_parryable = false
			velocity = Vector3(clampf(velocity.x * 0.4, -8.0, 8.0), maxf(4.0, velocity.y * 0.3), 0.0)
			if audio_chime != null:
				audio_chime.play_iron_clang()
			return

	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.024
		_spawn_spark_trail(Color(1.0, 0.48, 0.12, 0.86), 0.40)

	_state_timer -= delta
	if _state_timer <= 0.0:
		_end_tutorial_slowmo()
		_wall_recover_active = true
		attack_weight = &"light"
		is_parryable = false
		velocity = Vector3(velocity.x * 0.35, minf(velocity.y, 2.0), 0.0)


## ── 8) 机动大跳换位（高抛物线 vy = 15~18）──
func _start_leap_reposition() -> void:
	leap_reposition_count += 1
	var target_side: float = -1.0 if global_position.x >= 0.0 else 1.0
	var dest_x: float = target_side * randf_range(7.0, 14.0)
	var vy: float = randf_range(LEAP_VY_MIN, LEAP_VY_MAX)
	var air_time: float = (2.0 * vy) / _effective_leap_gravity()
	var vx: float = clampf((dest_x - global_position.x) / maxf(0.2, air_time), -19.5, 19.5)
	_facing = 1.0 if vx >= 0.0 else -1.0
	_enter_state(BossState.LEAP_REPOSITION, air_time + 0.45)
	velocity = Vector3(vx, vy, 0.0)
	if audio_chime != null:
		audio_chime.play_bounce_boing()


func _process_leap_reposition(delta: float) -> void:
	velocity.y -= _effective_leap_gravity() * delta
	global_position += velocity * delta
	if global_position.x < ARENA_MIN_X:
		global_position.x = ARENA_MIN_X
		velocity.x = absf(velocity.x) * 0.7
	elif global_position.x > ARENA_MAX_X:
		global_position.x = ARENA_MAX_X
		velocity.x = -absf(velocity.x) * 0.7
	if global_position.y <= ARENA_MIN_Y and velocity.y <= 0.0:
		global_position.y = ARENA_MIN_Y
		velocity = Vector3.ZERO
		camera_shake_requested.emit(0.12, 0.08)
		_enter_state(BossState.PATROL, 0.36 if phase == 1 else 0.28)
		return
	_state_timer -= delta
	if _state_timer <= 0.0:
		global_position.y = maxf(ARENA_MIN_Y, global_position.y)
		_enter_state(BossState.PATROL, 0.34)


## 蓄力共用提示：白烟喷涌 + 升调蒸汽脉冲 + 最后 0.25s 叮铃 + 前 2 次 0.35x 慢镜
func _tick_telegraph_cues(delta: float, progress: float) -> void:
	is_parryable = _state_timer <= 0.38
	is_telegraphing = is_parryable
	_steam_timer -= delta
	if _steam_timer <= 0.0:
		_steam_timer = lerpf(0.11, 0.045, progress)
		_spawn_steam_puff(global_position + Vector3(-_facing * 0.7, 0.35, 0.35))
	if not _mid_whistle_played and progress >= 0.48:
		_mid_whistle_played = true
		if audio_chime != null:
			audio_chime.play_beetle_steam_chug()
	if not _bell_rang_this_charge and _state_timer <= FINAL_BELL_LEAD_SEC:
		_bell_rang_this_charge = true
		if audio_chime != null:
			audio_chime.play_beetle_bell_ring()
	if _state_timer <= SLOWMO_LEAD_SEC and not _slowmo_applied_this_charge:
		_slowmo_applied_this_charge = true
		if heavy_charges_started <= 2 and not has_succeeded_heavy_parry_once:
			_begin_tutorial_slowmo()


## ── 弹球狂欢飞行（6 子步防穿墙 + 4 块斜角导流板真实法线折射）──
func _process_pinball_flight(delta: float) -> void:
	pinball_timer += delta
	if pinball_timer >= pinball_duration:
		_end_pinball_wave_timeout()
		return
	if pinball_vulnerable:
		# 玩家松开 B 停弹后，自己打飞的 Boss 绝不反手碰伤玩家！
		stun_timer = maxf(0.01, pinball_duration - pinball_timer)

	var spd: float = velocity.length()
	if spd < 0.05:
		velocity = Vector3(-_facing * 0.6, 0.8, 0.0).normalized() * PINBALL_MIN_SPEED
		spd = PINBALL_MIN_SPEED
	if pinball_timer >= PINBALL_NO_DAMP_UNTIL:
		spd = spd * maxf(0.0, 1.0 - PINBALL_LINEAR_DAMP * delta)
	spd = clampf(spd, PINBALL_MIN_SPEED, PINBALL_MAX_SPEED)
	velocity = velocity.normalized() * spd

	var bounced: bool = _move_boss_substeps(delta, true)
	if bounced:
		var b_spd: float = clampf(velocity.length(), PINBALL_MIN_SPEED, PINBALL_MAX_SPEED)
		velocity = velocity.normalized() * b_spd
		if audio_chime != null:
			audio_chime.play_bounce_boing()
		camera_shake_requested.emit(0.14, 0.08)

	# 防卡死保底：连续 0.35s 位移 < 0.25m 强制弹出回厅心 (0, 10.5)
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
		_spawn_spark_trail(Color(1.0, 0.329, 0.125, 0.78), 0.38)


## 高速 6 子步移动 + 墙体/导流板真实法线反弹
func _move_boss_substeps(delta: float, bounce_on_hit: bool) -> bool:
	var spd: float = velocity.length()
	var substeps: int = 1
	if spd > 13.0:
		substeps = clampi(int(ceilf((spd * delta) / 0.16)), 2, 6)
	var step_dt: float = delta / float(substeps)
	var any_hit: bool = false

	for _s in range(substeps):
		global_position += velocity * step_dt
		var hit_step: bool = false
		if global_position.x < ARENA_MIN_X:
			global_position.x = ARENA_MIN_X
			if bounce_on_hit:
				velocity.x = absf(velocity.x)
			hit_step = true
		elif global_position.x > ARENA_MAX_X:
			global_position.x = ARENA_MAX_X
			if bounce_on_hit:
				velocity.x = -absf(velocity.x)
			hit_step = true
		if global_position.y < ARENA_MIN_Y:
			global_position.y = ARENA_MIN_Y
			if bounce_on_hit:
				velocity.y = absf(velocity.y)
				if absf(velocity.y) < 6.0:
					velocity.y = 9.0
			hit_step = true
		elif global_position.y > ARENA_MAX_Y:
			global_position.y = ARENA_MAX_Y
			if bounce_on_hit:
				velocity.y = -absf(velocity.y)
			hit_step = true

		# 真实检测 4 块斜角导流板（圆 vs 定向矩形）
		if not _arena_deflectors.is_empty():
			var hit_c := Vector3(global_position.x, global_position.y + HIT_CENTER_OFFSET_Y, 0.0)
			for d in _arena_deflectors:
				var center: Vector3 = d["center"]
				var normal: Vector3 = d["normal"]
				var tangent: Vector3 = d["tangent"]
				var half_len: float = float(d["half_len"])
				var half_thick: float = float(d["half_thick"])
				var rel: Vector3 = hit_c - center
				var u: float = rel.dot(tangent)
				var v: float = rel.dot(normal)
				var cu: float = clampf(u, -half_len, half_len)
				var cv: float = clampf(v, -half_thick, half_thick)
				var diff_u: float = u - cu
				var diff_v: float = v - cv
				var dist_sq: float = diff_u * diff_u + diff_v * diff_v
				if dist_sq < PINBALL_RADIUS * PINBALL_RADIUS:
					var dist: float = sqrt(dist_sq)
					var push_n: Vector3 = normal
					if dist > 0.001:
						push_n = (tangent * diff_u + normal * diff_v).normalized()
					if push_n.dot(normal) < -0.2:
						push_n = normal
					var pen: float = PINBALL_RADIUS - dist + 0.05
					global_position += push_n * pen
					hit_c = Vector3(global_position.x, global_position.y + HIT_CENTER_OFFSET_Y, 0.0)
					if bounce_on_hit:
						var reflected: Vector3 = velocity.bounce(push_n)
						if reflected.dot(push_n) < 0.15 * reflected.length():
							reflected = push_n * maxf(PINBALL_MIN_SPEED, velocity.length())
						velocity = reflected
					hit_step = true

		if hit_step:
			any_hit = true
			if not bounce_on_hit:
				break
	return any_hit


func rescue_to_center() -> void:
	_stuck_timer = 0.0
	_stuck_anchor = global_position
	var to_center := Vector3(0.0 - global_position.x, 10.5 - get_hit_center().y, 0.0)
	if to_center.length_squared() < 0.04:
		to_center = Vector3(1.0, 1.0, 0.0)
	velocity = to_center.normalized() * 19.0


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
		_enter_state(BossState.PATROL, 0.48 if phase == 1 else 0.36)


func _process_phase_transition(delta: float) -> void:
	_state_timer -= delta
	global_position.y = move_toward(global_position.y, 0.0, 16.0 * delta)
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		_start_leap_reposition()


## 统一入口：仅由玩家 B+LB 重钟弹反调用，开启 Boss 可被弹射态（pinball_vulnerable = true）
func _begin_player_pinball_flight(launch_vel: Vector3, player_launch_vel: Vector3 = Vector3.ZERO, emit_clash: bool = true) -> void:
	var v := Vector3(launch_vel.x, launch_vel.y, 0.0)
	if v.length_squared() < 0.01:
		v = Vector3(0.0, 1.0, 0.0)
	var spd: float = clampf(v.length(), 22.0, PINBALL_MAX_SPEED)
	var final_vel: Vector3 = v.normalized() * spd
	pinball_timer = 0.0
	pinball_duration = PINBALL_DEFAULT_DURATION
	velocity = final_vel
	_enter_state(BossState.PINBALL_FLIGHT, 0.0)
	pinball_vulnerable = true
	player_launched = true
	stun_timer = pinball_duration
	wave_damage_dealt = 0
	wave_cap_reached = false
	_trail_timer = 0.0
	if emit_clash:
		heavy_clash_started.emit(final_vel, player_launch_vel)


## 单波打满 18 HP 封顶 → 解除可被弹射态并自动收势落地
func _end_pinball_wave_capped() -> void:
	if wave_cap_reached or is_defeated or permanently_defeated:
		return
	wave_cap_reached = true
	pinball_vulnerable = false
	player_launched = false
	velocity = Vector3(clampf(velocity.x * 0.2, -4.0, 4.0), -2.0, 0.0)
	if _player_ref != null and _player_ref.has_method("exit_pinball_rally"):
		_player_ref.call("exit_pinball_rally")
	_enter_state(BossState.COOLING_VENT, 1.45)
	_spawn_wall_sparks(get_hit_center())
	camera_shake_requested.emit(0.34, 0.22)
	_spawn_boss_popup("满载 %d 伤收势!" % wave_damage_dealt, Color(1.0, 0.92, 0.36))
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()
	boss_feedback.emit("满载收势！本波打满 %d HP，Boss 安全开盖喘息快补刀！" % wave_damage_dealt, Color(1.0, 0.88, 0.34))


func _end_pinball_wave_timeout() -> void:
	pinball_vulnerable = false
	player_launched = false
	velocity = Vector3.ZERO
	if _player_ref != null and _player_ref.has_method("exit_pinball_rally"):
		_player_ref.call("exit_pinball_rally")
	_enter_state(BossState.COOLING_VENT, 1.35)
	boss_feedback.emit("本波弹球收势（%d HP）· 散热喘息！趁机 X/J 连斩！" % wave_damage_dealt, Color(0.86, 0.92, 0.98))


## ★ 重钟弹反成功（B+LB 对撞任意重冲）→ 沿真实 2D 斜角爆飞双方！
func on_heavy_parried(player_pos: Vector3, aim_dir: Vector3 = Vector3.UP) -> void:
	if is_defeated or permanently_defeated:
		return
	has_succeeded_heavy_parry_once = true
	_end_tutorial_slowmo()

	var dir := Vector3(aim_dir.x, aim_dir.y, 0.0)
	if dir.length_squared() < 0.01:
		var away_sign: float = 1.0 if global_position.x >= player_pos.x else -1.0
		dir = Vector3(away_sign * 0.68, 0.73, 0.0)
	dir = dir.normalized()

	var p_dir := Vector3(-dir.x, -dir.y, 0.0)
	if player_pos.y < 1.8 and p_dir.y < 0.25:
		p_dir.y = maxf(0.55, absf(dir.y))
		if absf(p_dir.x) < 0.15:
			p_dir.x = -1.0 if global_position.x >= player_pos.x else 1.0
	p_dir = p_dir.normalized()

	var boss_spd: float = randf_range(26.0, 29.0)
	var player_spd: float = randf_range(26.0, 28.0)
	var boss_launch: Vector3 = dir * boss_spd
	var player_launch: Vector3 = p_dir * player_spd
	last_parry_boss_dir = dir
	last_parry_player_dir = p_dir

	_begin_player_pinball_flight(boss_launch, player_launch, true)

	if _player_ref != null and _player_ref.has_method("enter_pinball_rally"):
		_player_ref.call("enter_pinball_rally", player_launch, PINBALL_DEFAULT_DURATION)

	camera_shake_requested.emit(0.42, 0.25)
	hitstop_requested.emit(0.06)
	boss_feedback.emit("重钟爆弹！镜头拉远全景狂欢 · 单波封顶 18 HP！", Color(1.0, 0.88, 0.28))


## 轻 LB 弹反成功（如 TAIL_SWEEP_LIGHT）→ 震晕 1.1s 供 X/J 连斩或 B/F 重砸！
func on_parried(player_pos: Vector3, parry_tier: StringName = &"light") -> void:
	var is_heavy_state: bool = (
		state == BossState.HEAVY_TELEGRAPH
		or state == BossState.HEAVY_CHARGE
		or state == BossState.AERIAL_TELEGRAPH
		or state == BossState.AERIAL_DIVE
		or state == BossState.UPWARD_TELEGRAPH
		or state == BossState.UPWARD_RICOCHET
	)
	if parry_tier == &"heavy" and is_heavy_state:
		on_heavy_parried(player_pos, Vector3.UP)
		return
	if is_defeated or permanently_defeated:
		return
	_end_tutorial_slowmo()
	velocity = Vector3.ZERO
	_enter_state(BossState.STUN_FLIPPED, TAIL_SWEEP_PARRY_STUN)
	_spawn_boss_popup("弹反震晕!", Color(1.0, 0.94, 0.36))
	boss_feedback.emit("轻 LB 弹反成功！Boss 震晕 1.1s，快接 X/J 连斩或 B/F 重砸！", Color(1.0, 0.92, 0.34))


## 统一伤害结算（严守 50+50 硬锁转阶段 + 非玩家击飞禁吃机关伤 + 单波 18 HP 封顶！）
func apply_damage_with_phase_lock(amount: int, source: StringName = &"pinball") -> int:
	if amount <= 0 or is_defeated or permanently_defeated or state == BossState.PHASE_TRANSITION:
		return 0
	if source in WAVE_PINBALL_SOURCES and not player_launched:
		return 0
	var actual_amount: int = amount
	if player_launched and source in WAVE_PINBALL_SOURCES:
		var remaining_cap: int = WAVE_DAMAGE_CAP - wave_damage_dealt
		if remaining_cap <= 0:
			_end_pinball_wave_capped()
			return 0
		actual_amount = mini(amount, remaining_cap)

	_hurt_flash_timer = 0.14
	var old_hp: int = hp
	if phase == 1 and hp - actual_amount <= PHASE_2_THRESHOLD:
		hp = PHASE_2_THRESHOLD
		phase = 2
		var lock_dealt: int = old_hp - hp
		if player_launched and source in WAVE_PINBALL_SOURCES:
			wave_damage_dealt += lock_dealt
		_end_tutorial_slowmo()
		_apply_flag_visuals()
		_enter_state(BossState.PHASE_TRANSITION, 0.90)
		hp_changed.emit(hp, max_hp, phase)
		phase_changed.emit(phase)
		boss_feedback.emit("P2 暴走换旗！弹幕 4 颗 · 散热缩短 · 重冲提速（硬锁 50 HP）", Color(1.0, 0.42, 0.22))
		return lock_dealt

	hp = maxi(0, hp - actual_amount)
	var dealt: int = old_hp - hp
	if player_launched and source in WAVE_PINBALL_SOURCES:
		wave_damage_dealt += dealt
	hp_changed.emit(hp, max_hp, phase)
	if hp <= 0:
		_enter_defeated()
	elif player_launched and source in WAVE_PINBALL_SOURCES and wave_damage_dealt >= WAVE_DAMAGE_CAP:
		_end_pinball_wave_capped()
	elif source == &"jackpot":
		camera_shake_requested.emit(0.46, 0.28)
	return dealt


## 鸭子类型受击接口（清晰划分 X/J 2/1 伤、B/F 防跳背 vs 散热 5 伤、D-60 反吐 4 伤+短晕！）
func take_damage(amount: int, hit_dir: Vector3, _cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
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

	if is_heavy_hit:
		if state != BossState.STUN_FLIPPED and state != BossState.COOLING_VENT:
			var side: float = 1.0
			if _player_ref != null and _player_ref.global_position.x < global_position.x:
				side = -1.0
			_rejected_heavy_vel = Vector3(side * 10.0, 11.0, 0.0)
			if audio_chime != null:
				audio_chime.play_iron_clang()
			_spawn_boss_popup("滑溜！用 B+LB", Color(1.0, 0.80, 0.26))
			boss_feedback.emit("光滑铜笠滑开了！等散热/震晕再砸，或重冲按 B+LB！", Color(1.0, 0.78, 0.30))
			return false
		if _belly_slam_used:
			var side2: float = 1.0 if (_player_ref == null or _player_ref.global_position.x >= global_position.x) else -1.0
			_rejected_heavy_vel = Vector3(side2 * 8.0, 10.0, 0.0)
			return false
		_belly_slam_used = true
		_hit_cooldown = 0.20
		_last_heavy_response = {"preserve_vx": false, "bounce_vy": 11.5, "grant_overcharge": true}
		var slam_dealt: int = apply_damage_with_phase_lock(5, &"belly_slam")
		if audio_chime != null:
			audio_chime.play_iron_clang()
		_spawn_boss_popup("-%d 重砸!" % slam_dealt, Color(1.0, 0.86, 0.28))
		return slam_dealt > 0

	if hit_source == &"swallow_shot":
		_hit_cooldown = 0.22
		_end_tutorial_slowmo()
		var was_pinball_vuln: bool = is_pinball_vulnerable()
		var dealt_sw: int = apply_damage_with_phase_lock(4, &"swallow_shot")
		if was_pinball_vuln and not is_defeated and state != BossState.PHASE_TRANSITION:
			_spawn_boss_popup("-%d 追击反吐!" % dealt_sw, Color(0.45, 0.98, 0.90))
			boss_feedback.emit("空中追击反吐 -%d HP！弹球狂欢继续！" % dealt_sw, Color(0.45, 0.98, 0.90))
		else:
			if not is_defeated and state != BossState.PHASE_TRANSITION:
				_enter_state(BossState.STUN_FLIPPED, 0.80)
			_spawn_boss_popup("-%d 反吐!" % dealt_sw, Color(0.45, 0.98, 0.90))
			boss_feedback.emit("D-60 反吐命中 -%d HP！短晕 0.8s，快接 X/J 连斩！" % dealt_sw, Color(0.45, 0.98, 0.90))
		return dealt_sw > 0

	var is_ultimate_hit: bool = (
		hit_source == &"ultimate_shockwave"
		or hit_source == &"ultimate_cannon"
		or hit_source == &"ultimate_meteor"
	)
	if is_ultimate_hit:
		_hit_cooldown = 0.30
		_end_tutorial_slowmo()
		var dealt_ult: int = apply_damage_with_phase_lock(maxi(1, amount), hit_source)
		if not is_defeated and state != BossState.PHASE_TRANSITION and state != BossState.PINBALL_FLIGHT:
			_enter_state(BossState.STUN_FLIPPED, 1.40)
		_spawn_boss_popup("-%d 大招直伤!" % dealt_ult, Color(1.0, 0.90, 0.32))
		boss_feedback.emit("LT 大招命中 -%d HP！（借机关弹射仅限 B+LB！）" % dealt_ult, Color(1.0, 0.90, 0.32))
		return dealt_ult > 0

	# X/J 鞭击、踩踏与普通冲刺攻击（明确 2 HP 弱点全伤 vs 1 HP 正面轻伤！）
	var is_back_hit: bool = false
	if _player_ref != null and is_instance_valid(_player_ref):
		var dx: float = _player_ref.global_position.x - global_position.x
		if absf(dx) > 0.35 and signf(dx) == -signf(_facing):
			is_back_hit = true
	elif absf(hit_dir.x) > 0.25 and signf(hit_dir.x) == signf(_facing):
		is_back_hit = true

	var is_vulnerable_melee: bool = (
		state == BossState.COOLING_VENT
		or state == BossState.STUN_FLIPPED
		or state == BossState.RIVET_TELEGRAPH
		or state == BossState.RIVET_FIRE
		or is_back_hit
	)
	var dmg: int = 2 if is_vulnerable_melee else 1
	_hit_cooldown = 0.18
	var dealt_m: int = apply_damage_with_phase_lock(dmg, hit_source if hit_source != &"" else &"whip")
	if dealt_m <= 0:
		return false
	if is_vulnerable_melee:
		_spawn_boss_popup("-%d!" % dealt_m, Color(1.0, 0.92, 0.32))
		_spawn_wall_sparks(get_hit_center() + Vector3(-_facing * 0.4, 0.4, 0.35))
		camera_shake_requested.emit(0.14, 0.08)
	else:
		_spawn_boss_popup("-%d" % dealt_m, Color(0.92, 0.84, 0.68))
		if audio_chime != null:
			audio_chime.play_iron_clang()
	return true


func apply_stun(duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated or permanently_defeated or state == BossState.PINBALL_FLIGHT or state == BossState.STUN_FLIPPED or state == BossState.COOLING_VENT:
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
	action_history.clear()
	_belly_slam_used = false
	ricochet_bounces_left = 0
	_rivets_left = 0
	_hop_wave_spawned = false
	pinball_timer = 0.0
	pinball_duration = PINBALL_DEFAULT_DURATION
	pinball_vulnerable = false
	player_launched = false
	wave_damage_dealt = 0
	wave_cap_reached = false
	_apply_flag_visuals()
	_enter_state(BossState.PATROL, 0.55)
	hp_changed.emit(hp, max_hp, phase)


func force_retry_reset() -> void:
	_end_tutorial_slowmo()
	hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	has_succeeded_heavy_parry_once = false
	heavy_charges_started = 0
	ground_dash_count = 0
	aerial_dive_count = 0
	upward_ricochet_count = 0
	leap_reposition_count = 0
	tail_sweep_count = 0
	rivet_barrage_count = 0
	hop_shockwave_count = 0
	cooling_vent_count = 0
	last_rivets_fired = 0
	last_shockwaves_spawned = 0
	action_history.clear()
	last_ground_dash_speed = 0.0
	last_aerial_dive_speed = 0.0
	last_upward_ricochet_speed = 0.0
	last_ground_telegraph_dur = 0.0
	last_aerial_telegraph_dur = 0.0
	last_upward_telegraph_dur = 0.0
	_next_action_idx = 0
	_belly_slam_used = false
	ricochet_bounces_left = 0
	_rivets_left = 0
	_hop_wave_spawned = false
	_rejected_heavy_vel = Vector3.ZERO
	pinball_timer = 0.0
	pinball_duration = PINBALL_DEFAULT_DURATION
	pinball_vulnerable = false
	player_launched = false
	wave_damage_dealt = 0
	wave_cap_reached = false
	global_position = _home_pos
	velocity = Vector3.ZERO
	if _defeat_label != null:
		_defeat_label.visible = false
	_apply_flag_visuals()
	_enter_state(BossState.PATROL, 0.52)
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
		_flag_mat.albedo_color = Color(0.98, 0.96, 0.90)
		if _flag_x_overlay != null:
			_flag_x_overlay.visible = false
		if _flag_check_overlay != null:
			_flag_check_overlay.visible = true
	elif phase == 2:
		_flag_mat.albedo_color = Color(0.88, 0.22, 0.16)
		if _flag_x_overlay != null:
			_flag_x_overlay.visible = true
		if _flag_check_overlay != null:
			_flag_check_overlay.visible = false
	else:
		_flag_mat.albedo_color = Color(0.96, 0.86, 0.44)
		if _flag_x_overlay != null:
			_flag_x_overlay.visible = false
		if _flag_check_overlay != null:
			_flag_check_overlay.visible = false


func _update_visuals(delta: float) -> void:
	if _visual_root != null:
		_visual_root.scale.x = 1.0 if _facing >= 0.0 else -1.0
		_visual_root.position.z = 0.55 if is_in_active_dash() else 0.0

	var in_telegraph: bool = (
		state == BossState.HEAVY_TELEGRAPH
		or state == BossState.AERIAL_TELEGRAPH
		or state == BossState.UPWARD_TELEGRAPH
	)
	var in_rocket_charge: bool = (
		(state == BossState.HEAVY_CHARGE or state == BossState.AERIAL_DIVE or state == BossState.UPWARD_RICOCHET)
		and not _wall_recover_active
	)
	var in_cooling: bool = (state == BossState.COOLING_VENT)
	var in_sweep_warn: bool = (state == BossState.TAIL_SWEEP_TELEGRAPH or state == BossState.TAIL_SWEEP_ACTIVE)
	var charge_progress: float = clampf(1.0 - (_state_timer / _state_duration), 0.0, 1.0) if in_telegraph else 0.0

	# 散热掀盖 & 金弱点核演出
	if _vent_lid_pivot != null:
		var target_lid_rot: float = deg_to_rad(84.0) if in_cooling else 0.0
		_vent_lid_pivot.rotation.z = lerp_angle(_vent_lid_pivot.rotation.z, target_lid_rot, minf(1.0, delta * 12.0))
	if _vent_core != null:
		_vent_core.visible = in_cooling
		if in_cooling:
			var cp: float = 0.92 + 0.16 * sin(_anim_time * 16.0)
			_vent_core.scale = Vector3(cp, cp, cp)

	# 轻型横扫黄光警示弧
	if _sweep_warn_arc != null:
		_sweep_warn_arc.visible = in_sweep_warn
		if in_sweep_warn:
			var pulse_s: float = 1.0 + 0.18 * sin(_anim_time * 28.0)
			_sweep_warn_arc.scale = Vector3(1.08 if state == BossState.TAIL_SWEEP_ACTIVE else pulse_s, pulse_s, 1.0)
			if _sweep_warn_mat != null:
				_sweep_warn_mat.albedo_color = Color(1.0, 0.95, 0.36, 0.92 if state == BossState.TAIL_SWEEP_ACTIVE else 0.65)

	if _body_pivot != null:
		var target_scale := Vector3.ONE
		if in_telegraph:
			target_scale = Vector3(1.0 + 0.12 * charge_progress, 1.0 - 0.18 * charge_progress, 1.0)
		elif in_cooling:
			var breath: float = sin(_anim_time * 8.0) * 0.04
			target_scale = Vector3(1.0 + breath, 1.0 - breath, 1.0)
		_body_pivot.scale = _body_pivot.scale.lerp(target_scale, minf(1.0, delta * 18.0))

		if state == BossState.PINBALL_FLIGHT:
			_body_pivot.rotation.z += delta * 13.0 * signf(velocity.x if absf(velocity.x) > 0.2 else 1.0)
		elif state == BossState.STUN_FLIPPED:
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, PI, minf(1.0, delta * 12.0))
		elif in_telegraph or in_rocket_charge:
			var dir_x: float = current_charge_dir.x * _facing
			var tilt: float = atan2(current_charge_dir.y, maxf(0.15, absf(dir_x)))
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, clampf(tilt, -1.1, 1.1), minf(1.0, delta * 18.0))
		elif in_cooling:
			var pant_wobble: float = sin(_anim_time * 18.0) * 0.09
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, pant_wobble, minf(1.0, delta * 16.0))
		else:
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, 0.0, minf(1.0, delta * 12.0))

	if _wheel_l != null and _wheel_r != null:
		var spin: float = (-34.0 * delta) if (state == BossState.HEAVY_TELEGRAPH or state == BossState.UPWARD_TELEGRAPH) else (-velocity.x * 1.45 * delta)
		_wheel_l.rotation.z += spin
		_wheel_r.rotation.z += spin
		if _aux_wheel_l != null:
			_aux_wheel_l.rotation.z += spin * 1.6
		if _aux_wheel_r != null:
			_aux_wheel_r.rotation.z += spin * 1.6

	if _claw_l != null and _claw_r != null:
		var wiggle: float = sin(_anim_time * (22.0 if state == BossState.STUN_FLIPPED else (18.0 if in_telegraph else 4.0))) * 0.26
		_claw_l.rotation.z = wiggle
		_claw_r.rotation.z = -wiggle

	if _rocket_flame != null:
		_rocket_flame.visible = in_rocket_charge
		if in_rocket_charge:
			var f_pulse: float = 0.85 + 0.35 * sin(_anim_time * 48.0)
			_rocket_flame.scale = Vector3(1.0, f_pulse, 1.0)
	var hovering: bool = (state == BossState.AERIAL_TELEGRAPH or state == BossState.AERIAL_LEAP)
	if _hover_flame_l != null and _hover_flame_r != null:
		_hover_flame_l.visible = hovering
		_hover_flame_r.visible = hovering
		if hovering:
			var hpulse: float = 0.82 + 0.30 * sin(_anim_time * 42.0)
			_hover_flame_l.scale = Vector3(1.0, hpulse, 1.0)
			_hover_flame_r.scale = Vector3(1.0, hpulse, 1.0)

	var show_heavy_warn: bool = in_telegraph or in_rocket_charge
	if _heavy_ring != null:
		_heavy_ring.visible = show_heavy_warn
		if show_heavy_warn:
			var pulse: float = 1.0 + 0.16 * sin(_anim_time * 28.0)
			_heavy_ring.scale = Vector3(pulse, pulse, 1.0)

	var vuln_now: bool = is_pinball_vulnerable()
	if _pinball_shell != null:
		_pinball_shell.visible = vuln_now
		if vuln_now:
			var sp: float = 1.0 + 0.08 * sin(_anim_time * 32.0)
			_pinball_shell.scale = Vector3(sp, sp, sp)
	if _pinball_shell_ring != null:
		_pinball_shell_ring.visible = vuln_now
		if vuln_now:
			_pinball_shell_ring.rotation.y += delta * 14.0
			_pinball_shell_ring.rotation.x = deg_to_rad(90.0) + sin(_anim_time * 18.0) * 0.25
			var rp: float = 1.04 + 0.12 * sin(_anim_time * 26.0)
			_pinball_shell_ring.scale = Vector3(rp, rp, 1.0)

	if _laser_root != null:
		_laser_root.visible = in_telegraph
		if in_telegraph:
			var origin: Vector3 = get_hit_center() + Vector3(0.0, 0.0, 0.22)
			_laser_root.global_position = origin
			_laser_root.rotation = Vector3(0.0, 0.0, atan2(current_charge_dir.y, current_charge_dir.x))
			var narrow: float = lerpf(1.65, 0.55, charge_progress)
			var locked_flash: bool = (_state_timer <= SLOWMO_LEAD_SEC)
			var blink_a: float = 0.65 + 0.35 * absf(sin(_anim_time * (38.0 if locked_flash else 18.0)))
			_laser_outer.scale.y = narrow * (1.25 if locked_flash else 1.0)
			_laser_inner.scale.y = lerpf(0.85, 1.65, charge_progress)
			if _laser_outer_mat != null:
				_laser_outer_mat.albedo_color = Color(1.0, 0.22, 0.08, blink_a * 0.68)
			if _laser_inner_mat != null:
				_laser_inner_mat.albedo_color = (Color(1.0, 0.98, 0.80, 0.98) if locked_flash else Color(1.0, 0.86, 0.26, 0.94))

	if _prompt_label != null:
		if in_cooling:
			_prompt_label.text = "[安全输出! X/J 2伤 · B 5伤]"
			_prompt_label.modulate = Color(1.0, 0.94, 0.34, 0.72 + 0.28 * absf(sin(_anim_time * 12.0)))
			_prompt_label.visible = true
		elif in_sweep_warn:
			_prompt_label.text = "[轻 LB]"
			_prompt_label.modulate = Color(0.98, 0.92, 0.38, 0.68 + 0.32 * absf(sin(_anim_time * 16.0)))
			_prompt_label.visible = true
		elif show_heavy_warn and not has_succeeded_heavy_parry_once and heavy_charges_started <= 2:
			_prompt_label.text = "[B+LB]"
			_prompt_label.modulate = Color(1.0, 0.84, 0.24, 0.55 + 0.45 * absf(sin(_anim_time * 18.0)))
			_prompt_label.visible = true
		else:
			_prompt_label.visible = false

	if _chassis_mat != null and _dome_mat != null:
		if _hurt_flash_timer > 0.0:
			_chassis_mat.emission_enabled = true
			_chassis_mat.emission = Color(1.0, 0.88, 0.42)
			_chassis_mat.emission_energy_multiplier = 2.4
			_dome_mat.emission_enabled = true
			_dome_mat.emission = Color(1.0, 0.88, 0.42)
			_dome_mat.emission_energy_multiplier = 2.0
		elif in_telegraph:
			var heat_col: Color = Color(1.0, 0.34, 0.10).lerp(Color(1.0, 0.82, 0.48), charge_progress)
			_chassis_mat.emission_enabled = true
			_chassis_mat.emission = heat_col
			_chassis_mat.emission_energy_multiplier = lerpf(0.35, 3.6, charge_progress)
			_dome_mat.emission_enabled = true
			_dome_mat.emission = heat_col
			_dome_mat.emission_energy_multiplier = lerpf(0.25, 2.8, charge_progress)
		elif in_cooling:
			_chassis_mat.emission_enabled = true
			_chassis_mat.emission = Color(1.0, 0.72, 0.24)
			_chassis_mat.emission_energy_multiplier = 0.65
			_dome_mat.emission_enabled = true
			_dome_mat.emission = Color(1.0, 0.82, 0.28)
			_dome_mat.emission_energy_multiplier = 0.85
		elif in_rocket_charge or state == BossState.PINBALL_FLIGHT:
			_chassis_mat.emission_enabled = true
			_chassis_mat.emission = Color(1.0, 0.38, 0.12)
			_chassis_mat.emission_energy_multiplier = 1.6 if in_rocket_charge else 0.95
			_dome_mat.emission_enabled = true
			_dome_mat.emission = Color(1.0, 0.52, 0.18)
			_dome_mat.emission_energy_multiplier = 1.2 if in_rocket_charge else 0.5
		else:
			_chassis_mat.emission_enabled = false
			_dome_mat.emission_enabled = false

	if _headlight_mat != null:
		if is_defeated:
			var blink: float = 0.6 + 2.4 * maxf(0.0, sin(_anim_time * 7.0))
			_headlight_mat.emission = Color(0.98, 0.94, 0.72)
			_headlight_mat.emission_energy_multiplier = blink
		elif show_heavy_warn:
			_headlight_mat.emission = Color(1.0, 0.92, 0.64) if in_telegraph and _state_timer <= FINAL_BELL_LEAD_SEC else Color(1.0, 0.32, 0.10)
			_headlight_mat.emission_energy_multiplier = 4.2
		else:
			_headlight_mat.emission = Color(1.0, 0.86, 0.56)
			_headlight_mat.emission_energy_multiplier = 2.0


func _spawn_spark_trail(col: Color, radius: float = 0.36) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var spark := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	spark.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	spark.set_surface_override_material(0, mat)
	parent_node.add_child(spark)
	spark.global_position = Vector3(global_position.x, global_position.y + HIT_CENTER_OFFSET_Y, -0.05)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(spark, "scale", Vector3(0.18, 0.18, 0.18), 0.22)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tw.chain().tween_callback(spark.queue_free)


func _spawn_steam_puff(world_pos: Vector3) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var puff := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.28
	sph.height = 0.56
	puff.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.96, 0.98, 0.72)
	puff.set_surface_override_material(0, mat)
	parent_node.add_child(puff)
	puff.global_position = world_pos + Vector3(randf_range(-0.35, 0.35), randf_range(-0.1, 0.25), 0.1)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "global_position:y", puff.global_position.y + randf_range(0.9, 1.5), 0.36)
	tw.tween_property(puff, "scale", Vector3(1.8, 1.8, 1.8), 0.36)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.36)
	tw.chain().tween_callback(puff.queue_free)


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
	lbl.global_position = Vector3(global_position.x, global_position.y + 2.55, 0.65)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 0.85, 0.82).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.82).set_delay(0.30)
	tw.chain().tween_callback(lbl.queue_free)


func _spawn_wall_sparks(origin: Vector3) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.14, 0.14, 0.06)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.78, 0.36)
	for i in range(7):
		var sp := MeshInstance3D.new()
		sp.mesh = mesh
		sp.set_surface_override_material(0, mat)
		parent_node.add_child(sp)
		sp.global_position = origin
		var ang: float = TAU * float(i) / 7.0 + randf_range(-0.25, 0.25)
		var dest: Vector3 = origin + Vector3(cos(ang), sin(ang), 0.0) * randf_range(0.9, 1.9)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sp, "global_position", dest, 0.26)
		tw.tween_property(sp, "scale", Vector3.ZERO, 0.26)
		tw.chain().tween_callback(sp.queue_free)
