class_name BossCocoon
extends CharacterBody3D

## 09 · C-04 Boss「渊核母茧」（永久 0.0g 增压磁束封环舱）
## 独立人设（严禁继承 TestEnemy）：
## - 失重缓慢自转的裂纹瓷白球形蓄电母茧，裂隙内露出铆钉黄铜内核与暖琥珀能量核
## - P1 (92 → 46 HP) 前 20.0s 严禁发射静电针！仅慢飘暗炭渣电团供玩家体验 A+Y 圈地内爆
## - P2 (46 → 0 HP) 跨半血硬锁 46 HP 转阶段，催生 1–2 个局部可逆真空气泡与不切缆电环脉冲
## - 四类互动：
##   1) X/J 鞭击：常态 2 HP，破防/眩晕/滞留期间 3 HP
##   2) LB/D-60 吞针反吐：4 HP + 定身眩晕 1.5s
##   3) B+LB 迎击闭壳滚撞（红激光重招）：震停滞留 2.0s（SPIN_STALLED）供绕包
##   4) 铜缆闭环内爆：1~2 渣 6 HP / 3~5 渣 12 HP / 单包母茧 16 HP / 母茧+渣 20 HP (+过载 4 HP)
## - 温柔谢幕：瓷壳如花瓣般向上敞开，琥珀核化为宁静翡翠/暖金失重天灯，绝不爆碎

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal spawn_slag_requested(count: int, origin: Vector3)
signal fire_needle_requested(origin: Vector3, target_pos: Vector3)
signal spawn_moth_requested(origin: Vector3)
signal electric_ring_requested(origin: Vector3, radius: float)
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal damaged(dmg: int, source: StringName, world_pos: Vector3)
signal defeated_signal

enum CocoonState {
	DORMANT,
	DRIFT,
	SLAG_SPAWN,
	NEEDLE_WINDUP,
	ROLL_WINDUP,
	ROLL_RAM,
	SPIN_STALLED,
	MOTH_RELEASE,
	ELECTRIC_RING_WINDUP,
	STUNNED,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 92
const PHASE_2_THRESHOLD: int = 46
const NEEDLE_INTRO_GRACE_SEC: float = 20.0

const HIT_RADIUS: float = 1.72
const HIT_HALF_EXTENTS := Vector2(1.72, 1.72)

const WHIP_DAMAGE: int = 2
const WHIP_DAMAGE_WEAK: int = 3
const SWALLOW_SHOT_DAMAGE: int = 4
const SWALLOW_STUN_SEC: float = 1.5
const ROLL_PARRY_STALL_SEC: float = 2.6
const ROLL_LOCK_WARN_SEC: float = 0.28

const ARENA_MIN_X: float = -14.2
const ARENA_MAX_X: float = 14.2
const ARENA_MIN_Y: float = 2.8
const ARENA_MAX_Y: float = 19.2

const DRIFT_SPEED_P1: float = 2.4
const DRIFT_SPEED_P2: float = 3.1
const ROLL_WINDUP_P1: float = 0.85
const ROLL_WINDUP_P2: float = 0.72
const ROLL_RAM_SPEED_P1: float = 15.5
const ROLL_RAM_SPEED_P2: float = 18.0
const ROLL_RAM_DURATION: float = 0.88

const MOVE_CYCLE_P1_INTRO: Array[StringName] = [
	&"SLAG_SPAWN",
	&"ROLL_RAM",
	&"MOTH_RELEASE",
	&"SLAG_SPAWN",
]
const MOVE_CYCLE_P1: Array[StringName] = [
	&"SLAG_SPAWN",
	&"NEEDLE_VOLLEY",
	&"ROLL_RAM",
	&"MOTH_RELEASE",
]
const MOVE_CYCLE_P2: Array[StringName] = [
	&"NEEDLE_VOLLEY",
	&"ELECTRIC_RING",
	&"ROLL_RAM",
	&"SLAG_SPAWN",
	&"MOTH_RELEASE",
]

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

# 渊核母茧专属状态
var state: CocoonState = CocoonState.DORMANT
var needle_grace_timer: float = NEEDLE_INTRO_GRACE_SEC
var spin_stall_timer: float = 0.0
var needles_fired_count: int = 0
var rolls_done_count: int = 0
var roll_parry_stalls_count: int = 0
var last_damage_dealt: int = 0

var _player_ref: Node3D = null
var _slag_count_cb: Callable = Callable()
var _moth_count_cb: Callable = Callable()
var _home_pos := Vector3(5.5, 11.0, 0.0)
var _drift_target := Vector3(5.5, 11.0, 0.0)
var _roll_dir := Vector3(-1.0, 0.0, 0.0)
var _state_timer: float = 0.0
var _next_move_idx: int = 0
var _hurt_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _needles_left: int = 0
var _needle_cd: float = 0.0
var _anim_time: float = 0.0
var _shell_open_factor: float = 0.0
var _roll_aim_locked_emitted: bool = false
var _exhaust_timer: float = 0.0
var _phase_transition_pending: bool = false

# 几何视觉节点（瓷白裂壳 × 金缮裂纹 × 铆钉黄铜芯 × 暖琥珀内核 × 环绕电萤）
var _visual_root: Node3D
var _shell_pivot: Node3D
var _shell_upper: MeshInstance3D
var _shell_lower: MeshInstance3D
var _shell_left: MeshInstance3D
var _shell_right: MeshInstance3D
var _brass_core: MeshInstance3D
var _nucleus: MeshInstance3D
var _porcelain_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _nucleus_mat: StandardMaterial3D
var _kintsugi_mat: StandardMaterial3D
var _exhaust_mats: Array[StandardMaterial3D] = []
var _wisp_pivot: Node3D
var _wisp_mats: Array[StandardMaterial3D] = []
var _laser_line: MeshInstance3D
var _laser_mat: StandardMaterial3D
var _stun_stars: Node3D
var _weak_ring: MeshInstance3D
var _weak_ring_mat: StandardMaterial3D
var _ring_telegraph: MeshInstance3D
var _ring_telegraph_mat: StandardMaterial3D
var _lantern_light: OmniLight3D
var _status_label: Label3D
var _sys_font: SystemFont


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	axis_lock_linear_z = true
	_home_pos = Vector3(global_position.x, global_position.y, 0.0)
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
	var sph := SphereShape3D.new()
	sph.radius = HIT_RADIUS * 0.92
	col.shape = sph
	add_child(col)
	collision_mask = 1


## 搭建裂纹瓷白球形蓄电母茧（4 片瓷壳花瓣 + 铆钉黄铜核 + 琥珀核心）
func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_shell_pivot = Node3D.new()
	_shell_pivot.name = "ShellPivot"
	_visual_root.add_child(_shell_pivot)

	_porcelain_mat = StandardMaterial3D.new()
	_porcelain_mat.albedo_color = Color(0.90, 0.95, 0.98)
	_porcelain_mat.roughness = 0.28
	_porcelain_mat.metallic = 0.08

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = Color(0.84, 0.63, 0.24)
	_brass_mat.metallic = 0.84
	_brass_mat.roughness = 0.26

	_nucleus_mat = StandardMaterial3D.new()
	_nucleus_mat.albedo_color = Color(1.0, 0.72, 0.22)
	_nucleus_mat.emission_enabled = true
	_nucleus_mat.emission = Color(1.0, 0.60, 0.14)
	_nucleus_mat.emission_energy_multiplier = 2.8

	# 内层暖琥珀核心
	_nucleus = MeshInstance3D.new()
	var nm := SphereMesh.new()
	nm.radius = 0.72
	nm.height = 1.44
	nm.radial_segments = 24
	nm.rings = 14
	_nucleus.mesh = nm
	_nucleus.set_surface_override_material(0, _nucleus_mat)
	_visual_root.add_child(_nucleus)

	_lantern_light = OmniLight3D.new()
	_lantern_light.light_color = Color(1.0, 0.70, 0.26)
	_lantern_light.light_energy = 1.9
	_lantern_light.omni_range = 10.5
	_visual_root.add_child(_lantern_light)

	# 中层铆钉黄铜赤道环架
	_brass_core = MeshInstance3D.new()
	var btorus := TorusMesh.new()
	btorus.inner_radius = 1.02
	btorus.outer_radius = 1.24
	btorus.rings = 32
	btorus.ring_segments = 12
	_brass_core.mesh = btorus
	_brass_core.set_surface_override_material(0, _brass_mat)
	_shell_pivot.add_child(_brass_core)

	var btorus_v := MeshInstance3D.new()
	btorus_v.mesh = btorus
	btorus_v.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	btorus_v.set_surface_override_material(0, _brass_mat)
	_shell_pivot.add_child(btorus_v)

	# 8 颗黄铜铆钉点缀
	var rivet_m := SphereMesh.new()
	rivet_m.radius = 0.11
	rivet_m.height = 0.22
	for i in range(8):
		var r := MeshInstance3D.new()
		r.mesh = rivet_m
		var ang: float = TAU * float(i) / 8.0
		r.position = Vector3(cos(ang) * 1.24, sin(ang) * 1.24, 0.0)
		r.set_surface_override_material(0, _brass_mat)
		_shell_pivot.add_child(r)

	# 4 处金缮裂纹金带与 4 只斜角黄铜排气阀（破防/震停时亮起冒热光）
	_kintsugi_mat = StandardMaterial3D.new()
	_kintsugi_mat.albedo_color = Color(0.98, 0.80, 0.30)
	_kintsugi_mat.metallic = 0.72
	_kintsugi_mat.roughness = 0.22
	_kintsugi_mat.emission_enabled = true
	_kintsugi_mat.emission = Color(1.0, 0.76, 0.24)
	_kintsugi_mat.emission_energy_multiplier = 0.85
	var seam_m := BoxMesh.new()
	seam_m.size = Vector3(0.09, 0.82, 0.12)
	var vent_m := CylinderMesh.new()
	vent_m.top_radius = 0.14
	vent_m.bottom_radius = 0.20
	vent_m.height = 0.42
	_exhaust_mats.clear()
	for i in range(4):
		var vang: float = PI * 0.25 + PI * 0.5 * float(i)
		var seam := MeshInstance3D.new()
		seam.mesh = seam_m
		seam.position = Vector3(cos(vang) * 1.18, sin(vang) * 1.18, 0.22)
		seam.rotation = Vector3(0.0, 0.0, vang + 0.35)
		seam.set_surface_override_material(0, _kintsugi_mat)
		_shell_pivot.add_child(seam)

		var vent_mat := StandardMaterial3D.new()
		vent_mat.albedo_color = Color(0.76, 0.56, 0.22)
		vent_mat.metallic = 0.85
		vent_mat.roughness = 0.30
		vent_mat.emission_enabled = true
		vent_mat.emission = Color(1.0, 0.56, 0.16)
		vent_mat.emission_energy_multiplier = 0.25
		_exhaust_mats.append(vent_mat)
		var vent := MeshInstance3D.new()
		vent.mesh = vent_m
		vent.position = Vector3(cos(vang) * 1.48, sin(vang) * 1.48, 0.0)
		vent.rotation = Vector3(0.0, 0.0, vang - PI * 0.5)
		vent.set_surface_override_material(0, vent_mat)
		_shell_pivot.add_child(vent)

	# 4 颗失重环绕电萤（P1 暖琥珀 → P2 橙紫急旋 → 谢幕化作宁静青翠荧光尘埃）
	_wisp_pivot = Node3D.new()
	_wisp_pivot.name = "WispPivot"
	_visual_root.add_child(_wisp_pivot)
	_wisp_mats.clear()
	var wisp_m := SphereMesh.new()
	wisp_m.radius = 0.14
	wisp_m.height = 0.28
	for i in range(4):
		var wm := StandardMaterial3D.new()
		wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wm.albedo_color = Color(1.0, 0.82, 0.32)
		_wisp_mats.append(wm)
		var w := MeshInstance3D.new()
		w.mesh = wisp_m
		var wang: float = TAU * float(i) / 4.0
		w.position = Vector3(cos(wang) * 2.28, sin(wang) * 2.28, 0.18 if i % 2 == 0 else -0.18)
		w.set_surface_override_material(0, wm)
		_wisp_pivot.add_child(w)

	# 外层 4 片裂纹瓷白壳瓣（裂缝露出黄铜核与琥珀光，胜利时向上敞开成温柔天灯！）
	var petal_m := SphereMesh.new()
	petal_m.radius = 1.38
	petal_m.height = 0.72
	petal_m.radial_segments = 20
	petal_m.rings = 8

	_shell_upper = _make_shell_petal("PetalUpper", petal_m, Vector3(0.0, 0.96, 0.0), Vector3(0.0, 0.0, 0.0))
	_shell_lower = _make_shell_petal("PetalLower", petal_m, Vector3(0.0, -0.96, 0.0), Vector3(0.0, 0.0, PI))
	_shell_left = _make_shell_petal("PetalLeft", petal_m, Vector3(-0.96, 0.0, 0.0), Vector3(0.0, 0.0, PI * 0.5))
	_shell_right = _make_shell_petal("PetalRight", petal_m, Vector3(0.96, 0.0, 0.0), Vector3(0.0, 0.0, -PI * 0.5))

	# 闭壳滚撞红激光预告线（D-83 统一重威胁视觉语言，拉长至 36m 贯通全舱）
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.albedo_color = Color(1.0, 0.16, 0.14, 0.88)
	_laser_line = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(36.0, 0.18, 0.10)
	_laser_line.mesh = lm
	_laser_line.set_surface_override_material(0, _laser_mat)
	_laser_line.visible = false
	_visual_root.add_child(_laser_line)

	# 易围/滞留弱点光环
	_weak_ring_mat = StandardMaterial3D.new()
	_weak_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_weak_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_weak_ring_mat.albedo_color = Color(1.0, 0.88, 0.24, 0.88)
	_weak_ring = MeshInstance3D.new()
	var wr := TorusMesh.new()
	wr.inner_radius = 1.92
	wr.outer_radius = 2.12
	wr.rings = 40
	wr.ring_segments = 10
	_weak_ring.mesh = wr
	_weak_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_weak_ring.set_surface_override_material(0, _weak_ring_mat)
	_weak_ring.visible = false
	_visual_root.add_child(_weak_ring)

	# P2 电环预警圈
	_ring_telegraph_mat = StandardMaterial3D.new()
	_ring_telegraph_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_telegraph_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_telegraph_mat.albedo_color = Color(0.32, 0.92, 1.0, 0.72)
	_ring_telegraph = MeshInstance3D.new()
	_ring_telegraph.mesh = wr
	_ring_telegraph.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_ring_telegraph.set_surface_override_material(0, _ring_telegraph_mat)
	_ring_telegraph.visible = false
	_visual_root.add_child(_ring_telegraph)

	# 眩晕/震停金星环
	_stun_stars = Node3D.new()
	_stun_stars.position = Vector3(0.0, 2.35, 0.0)
	_stun_stars.visible = false
	_visual_root.add_child(_stun_stars)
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
		st.position = Vector3(cos(ang) * 1.12, 0.0, sin(ang) * 1.12)
		_stun_stars.add_child(st)

	_status_label = Label3D.new()
	_status_label.position = Vector3(0.0, 2.75, 0.55)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.font_size = 32
	_status_label.pixel_size = 0.011
	_status_label.outline_size = 7
	_status_label.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	_status_label.visible = false
	if _sys_font != null:
		_status_label.font = _sys_font
	add_child(_status_label)


func _make_shell_petal(petal_name: String, mesh: Mesh, pos: Vector3, rot: Vector3) -> MeshInstance3D:
	var p := MeshInstance3D.new()
	p.name = petal_name
	p.mesh = mesh
	p.position = pos
	p.rotation = rot
	p.scale = Vector3(0.86, 0.95, 0.86)
	p.set_surface_override_material(0, _porcelain_mat)
	_shell_pivot.add_child(p)
	return p


func set_player_ref(player_node: Node3D) -> void:
	_player_ref = player_node


func set_count_callbacks(slag_cb: Callable, moth_cb: Callable) -> void:
	_slag_count_cb = slag_cb
	_moth_count_cb = moth_cb


func wake_up() -> void:
	if is_defeated or state != CocoonState.DORMANT:
		return
	_pick_new_drift_target()
	_enter_state(CocoonState.DRIFT, 2.2)
	hp_changed.emit(hp, max_hp, phase)


func reset_boss(start_pos: Vector3) -> void:
	hp = MAX_HP
	max_hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	is_grabbed = false
	is_flung = false
	stun_timer = 0.0
	spin_stall_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	needle_grace_timer = NEEDLE_INTRO_GRACE_SEC
	needles_fired_count = 0
	rolls_done_count = 0
	roll_parry_stalls_count = 0
	last_damage_dealt = 0
	_next_move_idx = 0
	_hurt_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_needles_left = 0
	_needle_cd = 0.0
	_shell_open_factor = 0.0
	_roll_aim_locked_emitted = false
	_exhaust_timer = 0.0
	_phase_transition_pending = false
	global_position = Vector3(start_pos.x, start_pos.y, 0.0)
	_home_pos = global_position
	velocity = Vector3.ZERO
	_pick_new_drift_target()
	_enter_state(CocoonState.DRIFT, 1.8)
	_apply_phase_visuals()
	if _lantern_light != null:
		_lantern_light.light_color = Color(1.0, 0.70, 0.26)
		_lantern_light.light_energy = 1.9
	if _status_label != null:
		_status_label.visible = false
	hp_changed.emit(hp, max_hp, phase)


func get_hit_center() -> Vector3:
	return global_position


func get_hit_half_extents() -> Vector2:
	return HIT_HALF_EXTENTS


func get_attack_weight() -> StringName:
	return attack_weight


func allows_safe_bounce() -> bool:
	return true


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 4.5, "grant_overcharge": true}


## 生态变体（D-85 / exp-29 §5.1）：永久真空开局取消 20s 禁针保护，立刻放可吞静电针防干飘
func prepare_for_vacuum_mode() -> void:
	if is_defeated:
		return
	needle_grace_timer = 0.0
	if state == CocoonState.DRIFT or state == CocoonState.SLAG_SPAWN:
		_fire_one_needle()
func is_weak_exposed() -> bool:
	return spin_stall_timer > 0.0 or stun_timer > 0.0 or state == CocoonState.SPIN_STALLED or state == CocoonState.STUNNED


func get_state_display_text() -> String:
	match state:
		CocoonState.DORMANT:
			return "待机休眠"
		CocoonState.DRIFT:
			if phase == 1 and needle_grace_timer > 0.0:
				return "慢旋漂浮（保护期 %.0fs 禁针 · 绕钉圈渣）" % ceilf(needle_grace_timer)
			return "失重巡游（布钉闭环 / 推渣聚团）"
		CocoonState.SLAG_SPAWN:
			return "吐出暗炭渣电团（X/J 推聚一锅端！）"
		CocoonState.NEEDLE_WINDUP:
			return "放射静电针！（LB 吞针定身/远钉/过载缆）"
		CocoonState.ROLL_WINDUP:
			return "闭壳红激光蓄力！（准备 [B+LB] 震停！）"
		CocoonState.ROLL_RAM:
			return "闭壳滚撞！（[B+LB] 震停 2.0s 供绕包！）"
		CocoonState.SPIN_STALLED:
			return "壳体失衡原地旋！（%.1fs 快绕包 / X 3伤！）" % maxf(0.0, spin_stall_timer)
		CocoonState.MOTH_RELEASE:
			return "放出扯钉小电蛾！（X/J 秒斩护钉！）"
		CocoonState.ELECTRIC_RING_WINDUP:
			return "P2 扩散电环（不切铜缆，注意闪避）"
		CocoonState.STUNNED:
			return "吞针震晕中！（1.5s 易伤 3 HP / 好绕包！）"
		CocoonState.PHASE_TRANSITION:
			return "P2 真空气泡觉醒！（真空无空刹，RB 推进！）"
		CocoonState.DEFEATED:
			return "✓ 母茧敞开，化作宁静失重天灯"
	return "漂浮中"


## 主动触发一次闭壳滚撞预告（供节奏轮询与测试验证 B+LB 震停）
func start_roll_ram(target_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	if target_dir.length_squared() > 0.01:
		_roll_dir = Vector3(target_dir.x, target_dir.y, 0.0).normalized()
	elif _player_ref != null and is_instance_valid(_player_ref):
		var d: Vector3 = _player_ref.global_position - global_position
		d.z = 0.0
		_roll_dir = d.normalized() if d.length_squared() > 0.01 else Vector3.LEFT
	else:
		_roll_dir = Vector3.LEFT
	_roll_aim_locked_emitted = false
	var windup: float = ROLL_WINDUP_P2 if phase == 2 else ROLL_WINDUP_P1
	_enter_state(CocoonState.ROLL_WINDUP, windup)
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"heavy"
	if audio_chime != null:
		audio_chime.play_iron_clang()
	boss_feedback.emit("母茧闭壳红激光滚撞！用 [B+LB] 震停它 %.1fs！" % ROLL_PARRY_STALL_SEC, Color(1.0, 0.34, 0.24))


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hurt_cooldown = maxf(0.0, _hurt_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	stun_timer = maxf(0.0, stun_timer - delta)
	spin_stall_timer = maxf(0.0, spin_stall_timer - delta)
	if not is_defeated and phase == 1:
		needle_grace_timer = maxf(0.0, needle_grace_timer - delta)

	if is_defeated:
		velocity = velocity.move_toward(Vector3.ZERO, 5.0 * delta)
		_shell_open_factor = move_toward(_shell_open_factor, 1.0, 0.65 * delta)
		_update_visuals(delta)
		return

	_state_timer = maxf(0.0, _state_timer - delta)

	match state:
		CocoonState.DORMANT:
			velocity = Vector3.ZERO
		CocoonState.DRIFT:
			_tick_drift(delta)
			if _state_timer <= 0.0:
				_trigger_next_move()
		CocoonState.SLAG_SPAWN:
			velocity = velocity.move_toward(Vector3.ZERO, 8.0 * delta)
			if _state_timer <= 0.0:
				_enter_state(CocoonState.DRIFT, 2.4 if phase == 1 else 1.8)
		CocoonState.NEEDLE_WINDUP:
			velocity = velocity.move_toward(Vector3.ZERO, 8.0 * delta)
			_needle_cd -= delta
			if _needles_left > 0 and _needle_cd <= 0.0:
				_fire_one_needle()
				_needles_left -= 1
				_needle_cd = 0.62 if phase == 1 else 0.48
			elif _needles_left <= 0 and _state_timer <= 0.0:
				_enter_state(CocoonState.DRIFT, 2.1 if phase == 1 else 1.55)
		CocoonState.ROLL_WINDUP:
			velocity = velocity.move_toward(Vector3.ZERO, 12.0 * delta)
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			if _player_ref != null and is_instance_valid(_player_ref) and _state_timer > ROLL_LOCK_WARN_SEC:
				var d: Vector3 = _player_ref.global_position - global_position
				d.z = 0.0
				if d.length_squared() > 0.04:
					_roll_dir = d.normalized()
			elif not _roll_aim_locked_emitted:
				_roll_aim_locked_emitted = true
				if audio_chime != null:
					audio_chime.play_beetle_bell_ring()
			if _state_timer <= 0.0:
				var spd: float = ROLL_RAM_SPEED_P2 if phase == 2 else ROLL_RAM_SPEED_P1
				velocity = _roll_dir * spd
				rolls_done_count += 1
				_enter_state(CocoonState.ROLL_RAM, ROLL_RAM_DURATION)
				is_telegraphing = true
				is_parryable = true
				attack_weight = &"heavy"
				if audio_chime != null:
					audio_chime.play_beetle_steam_chug()
		CocoonState.ROLL_RAM:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			if _state_timer <= 0.0:
				velocity *= 0.25
				is_telegraphing = false
				is_parryable = false
				attack_weight = &"light"
				_enter_state(CocoonState.DRIFT, 1.8 if phase == 1 else 1.35)
		CocoonState.SPIN_STALLED:
			velocity = velocity.move_toward(Vector3.ZERO, 18.0 * delta)
			is_telegraphing = false
			is_parryable = false
			attack_weight = &"light"
			if spin_stall_timer <= 0.0 and _state_timer <= 0.0:
				_enter_state(CocoonState.DRIFT, 1.6)
		CocoonState.MOTH_RELEASE:
			velocity = velocity.move_toward(Vector3.ZERO, 8.0 * delta)
			if _state_timer <= 0.0:
				_enter_state(CocoonState.DRIFT, 2.0 if phase == 1 else 1.5)
		CocoonState.ELECTRIC_RING_WINDUP:
			velocity = velocity.move_toward(Vector3.ZERO, 10.0 * delta)
			if _state_timer <= 0.0:
				electric_ring_requested.emit(global_position, 8.5)
				if audio_chime != null:
					audio_chime.play_iron_clang()
				_enter_state(CocoonState.DRIFT, 1.85)
		CocoonState.STUNNED:
			velocity = velocity.move_toward(Vector3.ZERO, 16.0 * delta)
			is_telegraphing = false
			is_parryable = false
			attack_weight = &"light"
			if stun_timer <= 0.0 and _state_timer <= 0.0:
				_enter_state(CocoonState.DRIFT, 1.65)
		CocoonState.PHASE_TRANSITION:
			velocity = velocity.move_toward(Vector3.ZERO, 12.0 * delta)
			is_telegraphing = false
			is_parryable = false
			if _state_timer <= 0.0:
				_enter_state(CocoonState.DRIFT, 1.6)

	move_and_slide()
	_clamp_to_arena()
	_update_visuals(delta)


func _tick_drift(delta: float) -> void:
	var to_t: Vector3 = _drift_target - global_position
	to_t.z = 0.0
	if to_t.length() < 0.7:
		_pick_new_drift_target()
		to_t = _drift_target - global_position
		to_t.z = 0.0
	var spd: float = DRIFT_SPEED_P2 if phase == 2 else DRIFT_SPEED_P1
	var desired: Vector3 = to_t.normalized() * spd if to_t.length_squared() > 0.04 else Vector3.ZERO
	velocity = velocity.move_toward(desired, 4.5 * delta)


func _pick_new_drift_target() -> void:
	var tx: float = randf_range(-8.5, 8.5)
	var ty: float = randf_range(6.8, 15.6)
	_drift_target = Vector3(tx, ty, 0.0)


func _clamp_to_arena() -> void:
	var clamped: bool = false
	if global_position.x < ARENA_MIN_X:
		global_position.x = ARENA_MIN_X
		velocity.x = absf(velocity.x) * 0.65
		clamped = true
	elif global_position.x > ARENA_MAX_X:
		global_position.x = ARENA_MAX_X
		velocity.x = -absf(velocity.x) * 0.65
		clamped = true
	if global_position.y < ARENA_MIN_Y:
		global_position.y = ARENA_MIN_Y
		velocity.y = absf(velocity.y) * 0.65
		clamped = true
	elif global_position.y > ARENA_MAX_Y:
		global_position.y = ARENA_MAX_Y
		velocity.y = -absf(velocity.y) * 0.65
		clamped = true
	global_position.z = 0.0
	if clamped and state == CocoonState.ROLL_RAM:
		_roll_dir = velocity.normalized()


func _trigger_next_move() -> void:
	var cycle: Array[StringName]
	if phase == 2:
		cycle = MOVE_CYCLE_P2
	elif needle_grace_timer > 0.0:
		cycle = MOVE_CYCLE_P1_INTRO
	else:
		cycle = MOVE_CYCLE_P1

	var move_name: StringName = cycle[_next_move_idx % cycle.size()]
	_next_move_idx += 1

	# 严守 P1 前 20s 禁针铁律
	if move_name == &"NEEDLE_VOLLEY" and phase == 1 and needle_grace_timer > 0.0:
		move_name = &"SLAG_SPAWN"

	match move_name:
		&"SLAG_SPAWN":
			var cur_slag: int = int(_slag_count_cb.call()) if _slag_count_cb.is_valid() else 0
			var to_spawn: int = clampi(6 - cur_slag, 1, 3) if cur_slag < 8 else 0
			if to_spawn > 0:
				spawn_slag_requested.emit(to_spawn, global_position)
				if audio_chime != null:
					audio_chime.play_orb_pickup()
			_enter_state(CocoonState.SLAG_SPAWN, 0.85)
		&"NEEDLE_VOLLEY":
			_needles_left = 2 if phase == 2 else 1
			_needle_cd = 0.35
			_enter_state(CocoonState.NEEDLE_WINDUP, 1.35 if phase == 2 else 0.95)
		&"ROLL_RAM":
			start_roll_ram()
		&"MOTH_RELEASE":
			var cur_moths: int = int(_moth_count_cb.call()) if _moth_count_cb.is_valid() else 0
			if cur_moths < 2:
				spawn_moth_requested.emit(global_position)
				if audio_chime != null:
					audio_chime.play_flipper_snap()
			_enter_state(CocoonState.MOTH_RELEASE, 0.75)
		&"ELECTRIC_RING":
			_enter_state(CocoonState.ELECTRIC_RING_WINDUP, 0.92)
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
			boss_feedback.emit("P2 电环预警！闪避电环（绝不会切断已钉铜缆！）", Color(0.42, 0.94, 1.0))


func _fire_one_needle() -> void:
	if phase == 1 and needle_grace_timer > 0.0:
		return
	needles_fired_count += 1
	var target_pos: Vector3 = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else (global_position + Vector3.LEFT * 8.0)
	fire_needle_requested.emit(global_position, target_pos)
	if audio_chime != null:
		audio_chime.play_whip_slash()


func _enter_state(new_state: CocoonState, duration: float) -> void:
	state = new_state
	_state_timer = duration
	if new_state != CocoonState.ROLL_WINDUP and new_state != CocoonState.ROLL_RAM:
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"


## ── 统一伤害结算（含 P1→P2 46 HP 硬锁 + 温柔天灯谢幕）──
func take_damage(amount: int, _hit_dir: Vector3 = Vector3.ZERO, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated:
		return false
	if not ignore_cooldown and _hurt_cooldown > 0.0 and hit_source != &"loop_implosion" and hit_source != &"swallow_shot":
		return false

	var real_dmg: int = amount
	if hit_source == &"whip":
		real_dmg = WHIP_DAMAGE_WEAK if is_weak_exposed() else WHIP_DAMAGE
	elif hit_source == &"swallow_shot":
		real_dmg = SWALLOW_SHOT_DAMAGE

	if real_dmg <= 0:
		return false

	_hurt_cooldown = 0.20 if hit_source != &"loop_implosion" else 0.05
	_hurt_flash_timer = 0.24
	last_damage_dealt = real_dmg

	# P1 跨半血硬锁 46 HP 并切入 P2！
	if phase == 1 and hp > PHASE_2_THRESHOLD and (hp - real_dmg) <= PHASE_2_THRESHOLD:
		hp = PHASE_2_THRESHOLD
		_enter_phase_2()
	else:
		hp = maxi(0, hp - real_dmg)

	if hit_source == &"swallow_shot":
		apply_stun(SWALLOW_STUN_SEC, _hit_dir)
		boss_feedback.emit("吞针命中母茧！-%d HP & 定身眩晕 1.5s！" % real_dmg, Color(0.46, 0.98, 0.92))
	elif cause_stun and not is_defeated and state != CocoonState.PHASE_TRANSITION:
		apply_stun(0.95, _hit_dir)

	hp_changed.emit(hp, max_hp, phase)
	damaged.emit(real_dmg, hit_source, global_position)

	if hp <= 0 and not is_defeated:
		_trigger_gentle_defeat()
	return true


## 铜缆闭环内爆直伤（绝不触发倒地僵死，仅闪光小回弹，保持 0.0g 丝滑舞步节奏！）
func apply_loop_implosion_damage(dmg: int, centroid: Vector2) -> bool:
	if is_defeated or dmg <= 0:
		return false
	var away := Vector3(global_position.x - centroid.x, global_position.y - centroid.y, 0.0)
	var push_dir: Vector3 = away.normalized() if away.length_squared() > 0.04 else Vector3.UP
	velocity = push_dir * 4.8
	return take_damage(dmg, push_dir, false, true, &"loop_implosion")


func apply_stun(duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	stun_timer = maxf(stun_timer, duration)
	spin_stall_timer = 0.0
	velocity = Vector3.ZERO
	if state != CocoonState.PHASE_TRANSITION:
		_enter_state(CocoonState.STUNNED, duration)


## 轻弹反 LB / 重弹反 B+LB 回调
func on_parried(player_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if parry_tier == &"heavy":
		on_heavy_parried(player_pos, Vector3.ZERO)
		return
	apply_stun(1.0, global_position - player_pos)


## B+LB 重钟迎击闭壳滚撞 → 壳体失衡原地旋转滞留 2.0s！
func on_heavy_parried(_player_pos: Vector3, _aim_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	roll_parry_stalls_count += 1
	spin_stall_timer = ROLL_PARRY_STALL_SEC
	stun_timer = maxf(stun_timer, ROLL_PARRY_STALL_SEC)
	_exhaust_timer = ROLL_PARRY_STALL_SEC
	velocity = Vector3.ZERO
	_enter_state(CocoonState.SPIN_STALLED, ROLL_PARRY_STALL_SEC)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
		audio_chime.play_beetle_steam_chug()
	camera_shake_requested.emit(0.32, 0.22)
	hitstop_requested.emit(0.06)
	boss_feedback.emit("当——！B+LB 震破闭壳，母茧旋停 %.1fs！快布钉绕包！" % ROLL_PARRY_STALL_SEC, Color(1.0, 0.88, 0.26))


func _enter_phase_2() -> void:
	phase = 2
	needle_grace_timer = 0.0
	spin_stall_timer = 0.0
	stun_timer = 0.0
	_next_move_idx = 0
	velocity = Vector3.ZERO
	_exhaust_timer = 1.25
	_enter_state(CocoonState.PHASE_TRANSITION, 1.25)
	_apply_phase_visuals()
	phase_changed.emit(2)
	if audio_chime != null:
		audio_chime.play_ultimate_blast()
		audio_chime.play_beetle_bell_ring()
	camera_shake_requested.emit(0.38, 0.28)
	boss_feedback.emit("P2 开启！局部真空气泡出现（泡泡内无空气刹车，用 RB 喷气 · 绝不切缆！）", Color(0.76, 0.62, 1.0))


func _trigger_gentle_defeat() -> void:
	is_defeated = true
	permanently_defeated = true
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	spin_stall_timer = 0.0
	_enter_state(CocoonState.DEFEATED, 0.0)
	if audio_chime != null:
		audio_chime.play_save_bell()
		audio_chime.play_beetle_pass_sigh()
	if _nucleus_mat != null:
		_nucleus_mat.albedo_color = Color(0.56, 0.98, 0.82)
		_nucleus_mat.emission = Color(0.42, 0.96, 0.78)
		_nucleus_mat.emission_energy_multiplier = 2.4
	if _lantern_light != null:
		_lantern_light.light_color = Color(0.54, 0.98, 0.84)
		_lantern_light.light_energy = 2.8
		_lantern_light.omni_range = 16.0
	if _status_label != null:
		_status_label.text = "宁静天灯"
		_status_label.modulate = Color(0.60, 1.0, 0.86)
		_status_label.visible = true
	for wm in _wisp_mats:
		wm.albedo_color = Color(0.56, 0.98, 0.84)
	defeated_signal.emit()


func _apply_phase_visuals() -> void:
	if _nucleus_mat == null or is_defeated:
		return
	if phase == 2:
		_nucleus_mat.albedo_color = Color(1.0, 0.56, 0.16)
		_nucleus_mat.emission = Color(1.0, 0.44, 0.12)
		_nucleus_mat.emission_energy_multiplier = 3.4
		if _lantern_light != null:
			_lantern_light.light_color = Color(1.0, 0.54, 0.18)
	else:
		_nucleus_mat.albedo_color = Color(1.0, 0.72, 0.22)
		_nucleus_mat.emission = Color(1.0, 0.60, 0.14)
		_nucleus_mat.emission_energy_multiplier = 2.8
		if _lantern_light != null:
			_lantern_light.light_color = Color(1.0, 0.70, 0.26)


func _update_visuals(delta: float) -> void:
	if _shell_pivot != null:
		if state == CocoonState.SPIN_STALLED:
			_shell_pivot.rotation.z += delta * 14.5
		elif state == CocoonState.ROLL_RAM:
			_shell_pivot.rotation.z += delta * 11.0
		elif is_defeated:
			_shell_pivot.rotation.z += delta * 0.28
		else:
			_shell_pivot.rotation.z += delta * (0.85 if phase == 2 else 0.55)
		_shell_pivot.rotation.y = sin(_anim_time * 0.7) * 0.16

	# 瓷瓣呼吸 / P2 微张 / 胜利完全敞开化作温柔天灯
	var base_open: float = 0.08 if phase == 1 else 0.22
	if is_weak_exposed():
		base_open = 0.36
	var open_amt: float = lerpf(base_open, 0.92, _shell_open_factor)
	if _shell_upper != null:
		_shell_upper.position = Vector3(0.0, 0.96 + open_amt * 0.65, 0.0)
	if _shell_lower != null:
		_shell_lower.position = Vector3(0.0, -0.96 - open_amt * 0.65, 0.0)
	if _shell_left != null:
		_shell_left.position = Vector3(-0.96 - open_amt * 0.65, 0.0, 0.0)
	if _shell_right != null:
		_shell_right.position = Vector3(0.96 + open_amt * 0.65, 0.0, 0.0)

	# 受击闪光
	if _porcelain_mat != null:
		if _hurt_flash_timer > 0.0:
			_porcelain_mat.albedo_color = Color(1.0, 0.96, 0.76)
			_porcelain_mat.emission_enabled = true
			_porcelain_mat.emission = Color(1.0, 0.86, 0.36)
			_porcelain_mat.emission_energy_multiplier = 1.4
		elif state == CocoonState.ROLL_WINDUP or state == CocoonState.ROLL_RAM:
			_porcelain_mat.albedo_color = Color(1.0, 0.76, 0.72)
			_porcelain_mat.emission_enabled = true
			_porcelain_mat.emission = Color(1.0, 0.20, 0.14)
			_porcelain_mat.emission_energy_multiplier = 0.65
		else:
			_porcelain_mat.albedo_color = Color(0.90, 0.95, 0.98)
			_porcelain_mat.emission_enabled = false

	_exhaust_timer = maxf(0.0, _exhaust_timer - delta)
	if _wisp_pivot != null:
		var w_spd: float = 0.42 if is_defeated else (2.4 if phase == 2 else 1.15)
		if is_weak_exposed():
			w_spd = 4.2
		_wisp_pivot.rotation.z -= delta * w_spd
		_wisp_pivot.rotation.x = sin(_anim_time * 1.1) * 0.28
	if not is_defeated:
		var wisp_col: Color = Color(1.0, 0.54, 0.20) if phase == 2 else Color(1.0, 0.84, 0.34)
		if is_weak_exposed():
			wisp_col = Color(1.0, 0.94, 0.42)
		for wm in _wisp_mats:
			wm.albedo_color = wisp_col

	for em in _exhaust_mats:
		if _exhaust_timer > 0.0 or state == CocoonState.SPIN_STALLED:
			em.emission = Color(1.0, 0.72, 0.22)
			em.emission_energy_multiplier = 2.6 + 1.2 * sin(_anim_time * 24.0)
		else:
			em.emission = Color(1.0, 0.56, 0.16)
			em.emission_energy_multiplier = 0.55 if phase == 2 else 0.22

	# 受击/破防轻微抖动反馈（身体即 UI）
	if _shell_pivot != null:
		if is_weak_exposed() and not is_defeated:
			_shell_pivot.position = Vector3(sin(_anim_time * 48.0) * 0.07, cos(_anim_time * 41.0) * 0.06, 0.0)
		else:
			_shell_pivot.position = Vector3.ZERO

	# 红激光预告线（锁定瞬间加粗高亮提示 B+LB / RB！）
	if _laser_line != null:
		var show_laser: bool = state == CocoonState.ROLL_WINDUP
		_laser_line.visible = show_laser
		if show_laser:
			var locked: bool = _state_timer <= ROLL_LOCK_WARN_SEC
			var ang: float = atan2(_roll_dir.y, _roll_dir.x)
			_laser_line.rotation = Vector3(0.0, 0.0, ang)
			_laser_line.position = _roll_dir * 18.0
			_laser_line.scale = Vector3(1.0, 2.1 if locked else 1.0, 1.0)
			var pulse: float = 0.85 + 0.15 * sin(_anim_time * 52.0) if locked else (0.52 + 0.34 * sin(_anim_time * 24.0))
			_laser_mat.albedo_color = Color(1.0, 0.26 if locked else 0.16, 0.12, pulse)

	# 破防状态头顶醒目短字提示
	if _status_label != null and not is_defeated:
		if state == CocoonState.SPIN_STALLED:
			_status_label.text = "破壳！快绕包！%.1fs" % maxf(0.0, spin_stall_timer)
			_status_label.modulate = Color(1.0, 0.90, 0.28)
			_status_label.visible = true
		elif state == CocoonState.STUNNED:
			_status_label.text = "震晕！%.1fs" % maxf(0.0, stun_timer)
			_status_label.modulate = Color(0.50, 0.98, 0.92)
			_status_label.visible = true
		else:
			_status_label.visible = false

	# P2 电环预警圈（真实同步外扩，预警期从 0.95 蓄到 1.75，放环后由舞台做真实物理扩散）
	if _ring_telegraph != null:
		var show_ring: bool = state == CocoonState.ELECTRIC_RING_WINDUP
		_ring_telegraph.visible = show_ring
		if show_ring:
			var p: float = 1.0 - clampf(_state_timer / 0.92, 0.0, 1.0)
			var sc: float = lerpf(0.95, 1.75, p)
			_ring_telegraph.scale = Vector3(sc, sc, 1.0)
			_ring_telegraph_mat.albedo_color = Color(0.32, 0.92, 1.0, lerpf(0.35, 0.95, p))

	# 弱点 / 眩晕提示
	var weak: bool = is_weak_exposed() and not is_defeated
	if _weak_ring != null:
		_weak_ring.visible = weak
		if weak:
			var s: float = 1.0 + 0.08 * sin(_anim_time * 12.0)
			_weak_ring.scale = Vector3(s, s, 1.0)
	if _stun_stars != null:
		_stun_stars.visible = weak
		if weak:
			_stun_stars.rotation.y += delta * 4.5
