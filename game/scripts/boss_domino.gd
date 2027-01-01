class_name BossDomino
extends CharacterBody3D

## 05 · 砸锤监工 Boss（F11 · 破坏 vs 修理双结局重制版）
## 独立脚本，严禁继承 TestEnemy！
##
## 造型剪影（冷暖工业对比 · 无骨牌点数）：
## - 深青灰铸铁监工机甲（铜绿饰边、亮琥珀肩部警示条纹、无字哑光琥珀三角胸甲）
## - 独立宽檐黄铜工头帽：被弹反 / 眩晕 / 打断焊接时喷出白蒸汽弹飞旋转，停战变 NPC 时重新戴稳！
## - 无水平重复重冲；改为 6 招配合「12 槽桥梁 · 7 灯断料槽 · 双结局」：
##   1. MAG_CLAMP         ：D-83 红激光追踪磁钳（1.0–1.2s 锁人；高速爆冲挣脱 → 砸地自动碾碎 CRACKED；
##                          B+LB 重弹反 → 弹回焊臂 6(P1)/8(P2) HP + 1.3/1.6s 晕飞帽 + 固定震断 1 根梁！）
##   2. RIVET_SWING       ：近身夹钳轻挥（白金闪环，0 耗轻 LB 弹反 → 1.35s 晕飞帽）
##   3. SHEAR_BOLT_VOLLEY ：2(P1)/3(P2) 颗慢速可吞热铆钉（仅单按 LB 捕获 D-60 时停，反吐 4 HP）
##   4. STEAM_DROP        ：重踩低空不可弹反蒸汽波（can_parry=false，只能跳 A；自动碾碎地面 CRACKED 梁）
##   5. REPAIR_WELD       ：赴空槽焊接补梁 / 启动 2.7s 急铃（打断 → 晕 1.3s 且梁弹出为 CRACKED 不扣灯；
##                          挥空砸桥面 → 自动碾碎地面 CRACKED 梁）
##   6. RALLY_WHISTLE     ：左架释放栓被拉断后立刻吹哨（召 2 名新修补小工 + 立刻优先催动 MAG_CLAMP！）

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal hp_zero_reached
signal projectile_spawned(proj: EnemyProjectile)
signal swing_hit_check(center: Vector3, half_extents: Vector2)
signal steam_drop_triggered(boss_pos: Vector3, is_p2: bool)
signal mag_clamp_slammed(impact_x: float, was_deflected: bool)
signal mag_clamp_deflected(boss_pos: Vector3, damage: int, stun_sec: float)
signal repair_weld_completed(slot_idx: int)
signal repair_weld_interrupted(slot_idx: int, boss_pos: Vector3)
signal repair_weld_whiffed(boss_pos: Vector3)
signal rally_whistle_triggered
signal defeated_signal
signal npc_mode_entered
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)

enum BossState {
	DORMANT,
	PATROL,
	MAG_CLAMP_LOCK,
	MAG_CLAMP_STRIKE,
	RIVET_SWING_TELEGRAPH,
	RIVET_SWING_SLAM,
	VOLLEY_TELEGRAPH,
	VOLLEY_FIRE,
	STEAM_DROP_TELEGRAPH,
	STEAM_DROP_SLAM,
	REPAIR_WELD_MOVE,
	REPAIR_WELD_CHANNEL,
	RALLY_WHISTLE,
	STUNNED,
	PHASE_TRANSITION,
	COMBAT_DEFEATED,
	NPC_IDLE,
}

const MAX_HP: int = 220
const PHASE_2_THRESHOLD: int = 110
const HIT_CENTER_OFFSET_Y: float = 1.65
const ARENA_MIN_X: float = -10.8
const ARENA_MAX_X: float = 11.4

const PATROL_SPEED_P1: float = 4.2
const PATROL_SPEED_P2: float = 5.2

const MAG_LOCK_P1: float = 1.15
const MAG_LOCK_P2: float = 1.00
const MAG_STRIKE_DUR: float = 0.28
const MAG_DEFLECT_DMG_P1: int = 6
const MAG_DEFLECT_DMG_P2: int = 8
const MAG_DEFLECT_STUN_P1: float = 1.3
const MAG_DEFLECT_STUN_P2: float = 1.6
const MAG_ESCAPE_SPEED_THRESHOLD: float = 14.5

const SWING_TELEGRAPH_P1: float = 0.62
const SWING_TELEGRAPH_P2: float = 0.50
const SWING_PARRY_STUN: float = 1.35

const VOLLEY_TELEGRAPH_DUR: float = 0.54
const VOLLEY_SPEED_P1: float = 9.2
const VOLLEY_SPEED_P2: float = 10.6

const STEAM_TELEGRAPH_P1: float = 0.56
const STEAM_TELEGRAPH_P2: float = 0.44

const WELD_CHANNEL_P1: float = 1.45
const WELD_CHANNEL_P2: float = 0.95
const WELD_INTERRUPT_STUN: float = 1.3

const ULTIMATE_DMG: int = 6
const ULTIMATE_STUN_CAP: float = 1.2

const MOVE_CYCLE: Array[StringName] = [
	&"MAG_CLAMP",
	&"REPAIR_WELD",
	&"RIVET_SWING",
	&"SHEAR_BOLT_VOLLEY",
	&"STEAM_DROP",
	&"REPAIR_WELD",
]

# 对外鸭子类型契约（供 EevoPlayer 查询）
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var phase: int = 1
var is_defeated: bool = false
var permanently_defeated: bool = false
var npc_mode: bool = false
var is_telegraphing: bool = false
var is_parryable: bool = false
var is_grabbed: bool = false
var is_flung: bool = false
var stun_timer: float = 0.0
var attack_weight: StringName = &"light"

var state: BossState = BossState.PATROL
var audio_chime: AudioChime = null

# 战斗遥测计数
var mag_clamp_deflect_count: int = 0
var mag_clamp_escape_count: int = 0
var swing_parried_count: int = 0
var volley_shots_fired: int = 0
var weld_completed_count: int = 0
var weld_interrupted_count: int = 0
var rally_whistle_count: int = 0
var hat_pop_count: int = 0
var last_mag_clamp_damage: int = 0
var last_mag_clamp_stun: float = 0.0
var last_mag_clamp_impact_x: float = 0.0
var pending_rally_mag_clamp: bool = false
var bell_alarm_active: bool = false

# 外部桥梁上下文（由 proto_boss_domino.gd 喂入）
var _player_ref: Node3D = null
var _home_pos: Vector3 = Vector3(6.8, 0.0, 0.0)
var _facing: float = -1.0
var _state_timer: float = 0.0
var _patrol_timer: float = 0.85
var _move_index: int = 0
var _volley_left: int = 0
var _volley_gap_timer: float = 0.0
var _swing_did_strike: bool = false
var _steam_did_drop: bool = false
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _anim_time: float = 0.0
var _phase2_triggered: bool = false
var _tanky_hint_shown: bool = false
var _ultimate_stun_cap_frame: int = -1
var _hp_zero_emitted: bool = false

# MAG_CLAMP 红激光状态
var _mag_locked_pos: Vector3 = Vector3.ZERO
var _mag_clamp_resolved: bool = false
var _mag_clamp_did_hit_player: bool = false
var _mag_prime_fast: bool = false

# REPAIR_WELD 目标槽位
var _weld_target_slot: int = -1
var _weld_target_x: float = 0.0
var _has_open_slot_for_weld: bool = false
var _has_spare_source_for_weld: bool = false
var _open_slot_candidates: Array[Dictionary] = []

# 宽檐黄铜工头帽弹飞物理
var _hat_offset_y: float = 0.0
var _hat_offset_x: float = 0.0
var _hat_vel_y: float = 0.0
var _hat_vel_x: float = 0.0
var _hat_rot_z: float = 0.0
var _hat_spin_z: float = 0.0
var _hat_airborne: bool = false
var _hat_resting_on_floor: bool = false

# 几何分件引用
var _collider: CollisionShape3D = null
var _visual_root: Node3D = null
var _body_pivot: Node3D = null
var _foreman_cap: Node3D = null
var _iron_mat: StandardMaterial3D = null
var _verdigris_mat: StandardMaterial3D = null
var _brass_mat: StandardMaterial3D = null
var _amber_mat: StandardMaterial3D = null
var _lamp_mat: StandardMaterial3D = null
var _clamp_arm_l: Node3D = null
var _clamp_arm_r: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _mag_laser: MeshInstance3D = null
var _mag_laser_mat: StandardMaterial3D = null
var _mag_clamp_head: Node3D = null
var _swing_flash_ring: MeshInstance3D = null
var _stun_stars: Node3D = null
var _weld_spark_mesh: MeshInstance3D = null
var _steam_puffs: Array[MeshInstance3D] = []
var _steam_puff_timer: float = 0.0
var _npc_prompt_label: Label3D = null
var _sys_font: SystemFont = null


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	axis_lock_linear_z = true
	_home_pos = global_position
	_init_font()
	_ensure_collider()
	_build_visual_rig()
	_apply_visual_state()


func set_player_ref(player: Node3D) -> void:
	_player_ref = player


func set_bridge_weld_context(open_slots: Array[Dictionary], has_spare_source: bool, alarm_active: bool) -> void:
	_open_slot_candidates = open_slots
	_has_open_slot_for_weld = not open_slots.is_empty()
	_has_spare_source_for_weld = has_spare_source
	bell_alarm_active = alarm_active


func set_npc_prompt_visible(show_prompt: bool) -> void:
	if _npc_prompt_label != null:
		_npc_prompt_label.visible = npc_mode and show_prompt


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
		box.size = Vector3(2.45, 3.25, 2.2)
		_collider.shape = box
		_collider.position = Vector3(0.0, 1.62, 0.0)
		add_child(_collider)


func _build_visual_rig() -> void:
	if _visual_root != null:
		return
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_body_pivot.position = Vector3(0.0, 1.62, 0.0)
	_visual_root.add_child(_body_pivot)

	# 概念画配色：深青灰铸铁 + 铜绿饰边 + 亮琥珀肩条纹 + 哑光无字琥珀三角胸甲 + 黄铜宽檐帽
	_iron_mat = StandardMaterial3D.new()
	_iron_mat.albedo_color = Color(0.16, 0.23, 0.26)
	_iron_mat.metallic = 0.72
	_iron_mat.roughness = 0.44

	_verdigris_mat = StandardMaterial3D.new()
	_verdigris_mat.albedo_color = Color(0.28, 0.50, 0.47)
	_verdigris_mat.metallic = 0.48
	_verdigris_mat.roughness = 0.52

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = Color(0.84, 0.62, 0.24)
	_brass_mat.metallic = 0.86
	_brass_mat.roughness = 0.26

	_amber_mat = StandardMaterial3D.new()
	_amber_mat.albedo_color = Color(0.92, 0.62, 0.16)
	_amber_mat.metallic = 0.18
	_amber_mat.roughness = 0.62 # 哑光平滑无字三角胸甲

	var dark_steel := StandardMaterial3D.new()
	dark_steel.albedo_color = Color(0.11, 0.14, 0.16)
	dark_steel.metallic = 0.80
	dark_steel.roughness = 0.36

	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color(1.0, 0.86, 0.38)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1.0, 0.72, 0.18)
	_lamp_mat.emission_energy_multiplier = 2.0

	# 1. 深青灰铸铁厚重躯干 + 铜绿护框
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(2.16, 1.92, 1.62)
	torso.mesh = tm
	torso.set_surface_override_material(0, _iron_mat)
	_body_pivot.add_child(torso)

	var waist := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(1.88, 0.36, 1.54)
	waist.mesh = wm
	waist.position = Vector3(0.0, -0.96, 0.0)
	waist.set_surface_override_material(0, _verdigris_mat)
	_body_pivot.add_child(waist)

	# 平滑无字哑光琥珀三角胸甲（概念画核心剪影！）
	var chest_tri := MeshInstance3D.new()
	var cpm := PrismMesh.new()
	cpm.size = Vector3(1.42, 1.18, 0.24)
	chest_tri.mesh = cpm
	chest_tri.rotation.z = PI # 倒三角胸甲
	chest_tri.position = Vector3(0.0, 0.10, 0.82)
	chest_tri.set_surface_override_material(0, _amber_mat)
	_body_pivot.add_child(chest_tri)

	# 宽大双肩铜绿装甲 + 亮琥珀警示斜条纹
	for sx in [-1.0, 1.0]:
		var pauldron := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.86, 0.68, 1.48)
		pauldron.mesh = pm
		pauldron.position = Vector3(sx * 1.24, 0.72, 0.0)
		pauldron.rotation.z = -sx * 0.18
		pauldron.set_surface_override_material(0, _verdigris_mat)
		_body_pivot.add_child(pauldron)

		for st_i in range(2):
			var stripe := MeshInstance3D.new()
			var stm := BoxMesh.new()
			stm.size = Vector3(0.18, 0.64, 1.52)
			stripe.mesh = stm
			stripe.position = Vector3(sx * (1.08 + st_i * 0.28), 0.74, 0.0)
			stripe.rotation.z = -sx * 0.36
			stripe.set_surface_override_material(0, _amber_mat)
			_body_pivot.add_child(stripe)

	# 后背双蒸汽排气罐
	for sx in [-0.62, 0.62]:
		var flue := MeshInstance3D.new()
		var fm := CylinderMesh.new()
		fm.top_radius = 0.14
		fm.bottom_radius = 0.19
		fm.height = 0.78
		flue.mesh = fm
		flue.position = Vector3(sx, 1.18, -0.52)
		flue.set_surface_override_material(0, dark_steel)
		_body_pivot.add_child(flue)

	# 2. 监工圆拱头部 + 琥珀单眸视窗
	var head := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.62
	hm.bottom_radius = 0.70
	hm.height = 0.72
	head.mesh = hm
	head.position = Vector3(0.0, 1.26, 0.0)
	head.set_surface_override_material(0, _iron_mat)
	_body_pivot.add_child(head)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.76, 0.24, 0.22)
	visor.mesh = vm
	visor.position = Vector3(0.0, 1.26, 0.64)
	visor.set_surface_override_material(0, _lamp_mat)
	_body_pivot.add_child(visor)

	# 3. 独立宽檐黄铜工头帽（眩晕/弹反喷白汽弹飞！）
	_foreman_cap = Node3D.new()
	_foreman_cap.name = "BrassForemanCap"
	_foreman_cap.position = Vector3(0.0, 1.62, 0.0)
	_body_pivot.add_child(_foreman_cap)

	var brim := MeshInstance3D.new()
	var brm := CylinderMesh.new()
	brm.top_radius = 1.16
	brm.bottom_radius = 1.26
	brm.height = 0.10
	brim.mesh = brm
	brim.scale = Vector3(1.12, 1.0, 0.92)
	brim.set_surface_override_material(0, _brass_mat)
	_foreman_cap.add_child(brim)

	var crown := MeshInstance3D.new()
	var crm := SphereMesh.new()
	crm.radius = 0.66
	crm.height = 0.80
	crown.mesh = crm
	crown.position = Vector3(0.0, 0.28, 0.0)
	crown.scale = Vector3(1.06, 0.82, 0.96)
	crown.set_surface_override_material(0, _brass_mat)
	_foreman_cap.add_child(crown)

	var ridge := MeshInstance3D.new()
	var rgm := BoxMesh.new()
	rgm.size = Vector3(0.16, 0.22, 1.18)
	ridge.mesh = rgm
	ridge.position = Vector3(0.0, 0.56, 0.0)
	ridge.set_surface_override_material(0, _verdigris_mat)
	_foreman_cap.add_child(ridge)

	# 弹帽白蒸汽团
	_steam_puffs.clear()
	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.albedo_color = Color(0.95, 0.97, 0.99, 0.85)
	for i in range(4):
		var pf := MeshInstance3D.new()
		var pfm := SphereMesh.new()
		pfm.radius = 0.28
		pfm.height = 0.56
		pf.mesh = pfm
		pf.position = Vector3(cos(i * 1.57) * 0.42, 1.68, sin(i * 1.57) * 0.25)
		pf.set_surface_override_material(0, puff_mat)
		pf.visible = false
		_body_pivot.add_child(pf)
		_steam_puffs.append(pf)

	# 4. 左焊臂 & 右磁钳臂
	_clamp_arm_l = _build_arm_rig(Vector3(-1.55, 0.34, 0.16), -1.0, dark_steel, false)
	_clamp_arm_r = _build_arm_rig(Vector3(1.55, 0.34, 0.16), 1.0, dark_steel, true)
	_body_pivot.add_child(_clamp_arm_l)
	_body_pivot.add_child(_clamp_arm_r)

	# 5. 重型液压铁腿
	_leg_l = _build_leg_rig(Vector3(-0.62, -1.02, 0.0), dark_steel)
	_leg_r = _build_leg_rig(Vector3(0.62, -1.02, 0.0), dark_steel)
	_body_pivot.add_child(_leg_l)
	_body_pivot.add_child(_leg_r)

	# 6. MAG_CLAMP D-83 红激光追踪束 + 磁钳冲击头
	_mag_laser_mat = StandardMaterial3D.new()
	_mag_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mag_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mag_laser_mat.albedo_color = Color(1.0, 0.12, 0.10, 0.90)
	_mag_laser = MeshInstance3D.new()
	var mlm := BoxMesh.new()
	mlm.size = Vector3(1.0, 0.11, 0.11)
	_mag_laser.mesh = mlm
	_mag_laser.top_level = true
	_mag_laser.set_surface_override_material(0, _mag_laser_mat)
	_mag_laser.visible = false
	_visual_root.add_child(_mag_laser)

	_mag_clamp_head = Node3D.new()
	_mag_clamp_head.name = "MagClampHead"
	_mag_clamp_head.top_level = true
	_mag_clamp_head.visible = false
	var ch_body := MeshInstance3D.new()
	var chbm := BoxMesh.new()
	chbm.size = Vector3(1.15, 0.72, 0.92)
	ch_body.mesh = chbm
	ch_body.set_surface_override_material(0, _brass_mat)
	_mag_clamp_head.add_child(ch_body)
	var ch_core := MeshInstance3D.new()
	var chcm := SphereMesh.new()
	chcm.radius = 0.28
	chcm.height = 0.56
	ch_core.mesh = chcm
	ch_core.set_surface_override_material(0, _mag_laser_mat)
	_mag_clamp_head.add_child(ch_core)
	_visual_root.add_child(_mag_clamp_head)

	# 7. 轻挥白金闪环（区分于 D-83 红激光）
	_swing_flash_ring = MeshInstance3D.new()
	var trm := TorusMesh.new()
	trm.inner_radius = 1.38
	trm.outer_radius = 1.54
	trm.rings = 24
	trm.ring_segments = 8
	_swing_flash_ring.mesh = trm
	_swing_flash_ring.rotation.x = PI * 0.5
	_swing_flash_ring.position = Vector3(0.0, 1.55, 0.75)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(1.0, 0.94, 0.52, 0.88)
	_swing_flash_ring.set_surface_override_material(0, rmat)
	_swing_flash_ring.visible = false
	_visual_root.add_child(_swing_flash_ring)

	# 8. 焊接火花核心
	_weld_spark_mesh = MeshInstance3D.new()
	var wsm := SphereMesh.new()
	wsm.radius = 0.34
	wsm.height = 0.68
	_weld_spark_mesh.mesh = wsm
	var wsmat := StandardMaterial3D.new()
	wsmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wsmat.albedo_color = Color(1.0, 0.88, 0.34)
	_weld_spark_mesh.set_surface_override_material(0, wsmat)
	_weld_spark_mesh.position = Vector3(-1.35, 0.45, 0.72)
	_weld_spark_mesh.visible = false
	_visual_root.add_child(_weld_spark_mesh)

	# 9. 眩晕旋转金星
	_stun_stars = Node3D.new()
	_stun_stars.position = Vector3(0.0, 2.58, 0.0)
	_stun_stars.visible = false
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(1.0, 0.92, 0.28)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.82, 0.16)
	smat.emission_energy_multiplier = 3.0
	for i in range(4):
		var st := MeshInstance3D.new()
		var stm := BoxMesh.new()
		stm.size = Vector3(0.24, 0.24, 0.24)
		st.mesh = stm
		var ang: float = float(i) * PI * 0.5
		st.position = Vector3(cos(ang) * 1.05, 0.0, sin(ang) * 0.55)
		st.rotation = Vector3(0.7, 0.7, 0.0)
		st.set_surface_override_material(0, smat)
		_stun_stars.add_child(st)
	_body_pivot.add_child(_stun_stars)

	# 10. NPC 友好停战占位提示（仅 SABOTAGE_SPARE 靠近显示）
	_npc_prompt_label = Label3D.new()
	_npc_prompt_label.text = "[X/Y] 交谈（NPC 占位）"
	_npc_prompt_label.font_size = 34
	_npc_prompt_label.pixel_size = 0.011
	_npc_prompt_label.position = Vector3(0.0, 4.15, 0.65)
	_npc_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_npc_prompt_label.no_depth_test = true
	_npc_prompt_label.modulate = Color(0.70, 0.98, 0.84)
	_npc_prompt_label.outline_size = 7
	_npc_prompt_label.outline_modulate = Color(0.04, 0.06, 0.09, 0.95)
	if _sys_font != null:
		_npc_prompt_label.font = _sys_font
	_npc_prompt_label.visible = false
	_visual_root.add_child(_npc_prompt_label)


func _build_arm_rig(pos: Vector3, side: float, dark_steel: StandardMaterial3D, is_clamp: bool) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	var upper := MeshInstance3D.new()
	var um := BoxMesh.new()
	um.size = Vector3(0.42, 1.24, 0.42)
	upper.mesh = um
	upper.position = Vector3(0.0, -0.34, 0.0)
	upper.set_surface_override_material(0, dark_steel)
	pivot.add_child(upper)

	var hand := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.76, 0.62, 0.66) if is_clamp else Vector3(0.56, 0.72, 0.56)
	hand.mesh = hm
	hand.position = Vector3(side * 0.08, -1.04, 0.0)
	hand.set_surface_override_material(0, _brass_mat if is_clamp else _verdigris_mat)
	pivot.add_child(hand)

	var jaw := MeshInstance3D.new()
	var jm := BoxMesh.new()
	jm.size = Vector3(0.28, 0.44, 0.54)
	jaw.mesh = jm
	jaw.position = Vector3(side * 0.34, -1.32, 0.0)
	jaw.set_surface_override_material(0, _amber_mat if is_clamp else _brass_mat)
	pivot.add_child(jaw)
	return pivot


func _build_leg_rig(pos: Vector3, dark_steel: StandardMaterial3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	var leg := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.52, 0.68, 0.68)
	leg.mesh = lm
	leg.position = Vector3(0.0, -0.30, 0.0)
	leg.set_surface_override_material(0, dark_steel)
	pivot.add_child(leg)

	var foot := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.76, 0.24, 0.92)
	foot.mesh = fm
	foot.position = Vector3(0.0, -0.56, 0.08)
	foot.set_surface_override_material(0, _iron_mat)
	pivot.add_child(foot)
	return pivot


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_steam_puff_timer = maxf(0.0, _steam_puff_timer - delta)
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)

	_tick_foreman_cap(delta)

	if is_defeated or npc_mode:
		_update_visuals(delta)
		return

	if hp <= 0:
		_update_visuals(delta)
		return

	match state:
		BossState.DORMANT:
			velocity = Vector3.ZERO
		BossState.PATROL:
			_tick_patrol(delta)
		BossState.MAG_CLAMP_LOCK:
			_tick_mag_clamp_lock(delta)
		BossState.MAG_CLAMP_STRIKE:
			_tick_mag_clamp_strike(delta)
		BossState.RIVET_SWING_TELEGRAPH:
			_tick_swing_telegraph(delta)
		BossState.RIVET_SWING_SLAM:
			_tick_swing_slam(delta)
		BossState.VOLLEY_TELEGRAPH:
			_tick_volley_telegraph(delta)
		BossState.VOLLEY_FIRE:
			_tick_volley_fire(delta)
		BossState.STEAM_DROP_TELEGRAPH:
			_tick_steam_telegraph(delta)
		BossState.STEAM_DROP_SLAM:
			_tick_steam_slam(delta)
		BossState.REPAIR_WELD_MOVE:
			_tick_weld_move(delta)
		BossState.REPAIR_WELD_CHANNEL:
			_tick_weld_channel(delta)
		BossState.RALLY_WHISTLE:
			_tick_rally_whistle(delta)
		BossState.STUNNED:
			_tick_stunned(delta)
		BossState.PHASE_TRANSITION:
			_tick_phase_transition(delta)

	global_position.z = 0.0
	global_position.x = clampf(global_position.x, ARENA_MIN_X, ARENA_MAX_X)
	global_position.y = maxf(0.0, global_position.y)
	_update_visuals(delta)


func pop_foreman_cap(side_bias: float = 0.0) -> void:
	if npc_mode:
		return
	hat_pop_count += 1
	_hat_airborne = true
	_hat_resting_on_floor = false
	_hat_offset_y = maxf(_hat_offset_y, 0.14)
	_hat_vel_y = 7.6
	_hat_vel_x = side_bias * 2.2
	_hat_spin_z = 9.0 if (_facing >= 0.0) else -9.0
	_steam_puff_timer = 0.42


func _tick_foreman_cap(delta: float) -> void:
	if npc_mode:
		# 停战变 NPC：工头帽重新戴稳！
		_hat_airborne = false
		_hat_resting_on_floor = false
		_hat_offset_y = move_toward(_hat_offset_y, 0.0, delta * 8.0)
		_hat_offset_x = move_toward(_hat_offset_x, 0.0, delta * 8.0)
		_hat_rot_z = move_toward(_hat_rot_z, 0.0, delta * 8.0)
		return
	if is_defeated:
		_hat_airborne = false
		_hat_resting_on_floor = true
		_hat_offset_y = move_toward(_hat_offset_y, -2.1, delta * 9.0)
		_hat_offset_x = move_toward(_hat_offset_x, -1.6, delta * 5.0)
		_hat_rot_z = move_toward(_hat_rot_z, 0.55, delta * 5.0)
		return
	if not _hat_airborne:
		_hat_offset_y = move_toward(_hat_offset_y, 0.0, delta * 4.5)
		_hat_offset_x = move_toward(_hat_offset_x, 0.0, delta * 4.5)
		_hat_rot_z = move_toward(_hat_rot_z, 0.0, delta * 5.0)
		return
	_hat_vel_y -= 23.0 * delta
	_hat_offset_y += _hat_vel_y * delta
	_hat_offset_x += _hat_vel_x * delta
	_hat_rot_z += _hat_spin_z * delta
	if _hat_offset_y <= 0.0 and _hat_vel_y < 0.0:
		_hat_offset_y = 0.0
		_hat_offset_x = 0.0
		_hat_vel_y = 0.0
		_hat_vel_x = 0.0
		_hat_spin_z = 0.0
		_hat_airborne = false
		_hat_rot_z = clampf(sin(_anim_time * 16.0) * 0.20, -0.22, 0.22)


func _tick_patrol(delta: float) -> void:
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	attack_weight = &"light"
	_face_player()
	var spd: float = PATROL_SPEED_P2 if phase == 2 else PATROL_SPEED_P1
	var px: float = _player_ref.global_position.x if (_player_ref != null and is_instance_valid(_player_ref)) else 0.0
	var dx: float = px - global_position.x
	if absf(dx) > 4.6:
		global_position.x += signf(dx) * spd * delta
	elif absf(dx) < 2.2:
		global_position.x -= signf(dx) * spd * 0.25 * delta

	_patrol_timer -= delta
	if _patrol_timer <= 0.0:
		if pending_rally_mag_clamp:
			pending_rally_mag_clamp = false
			start_mag_clamp(true)
		else:
			_pick_next_move()


func _pick_next_move() -> void:
	var mv: StringName = MOVE_CYCLE[_move_index % MOVE_CYCLE.size()]
	_move_index += 1
	match mv:
		&"MAG_CLAMP":
			start_mag_clamp(false)
		&"REPAIR_WELD":
			if _has_open_slot_for_weld and _has_spare_source_for_weld:
				start_repair_weld()
			else:
				start_rivet_swing()
		&"RIVET_SWING":
			start_rivet_swing()
		&"SHEAR_BOLT_VOLLEY":
			start_shear_bolt_volley()
		&"STEAM_DROP":
			start_steam_drop()
		_:
			start_mag_clamp(false)


## 招式 1：MAG_CLAMP（D-83 唯一红激光非冲锋招！高速逃脱砸碎 CRACKED / B+LB 重弹反 6-8 HP + 1.3-1.6s 晕 + 震断固定 1 梁）
func start_mag_clamp(fast_prime: bool = false) -> void:
	if is_defeated or npc_mode:
		return
	state = BossState.MAG_CLAMP_LOCK
	_mag_prime_fast = fast_prime
	var base_lock: float = MAG_LOCK_P2 if phase == 2 else MAG_LOCK_P1
	_state_timer = base_lock * (0.72 if fast_prime else 1.0)
	_mag_clamp_resolved = false
	_mag_clamp_did_hit_player = false
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"heavy"
	_face_player()
	_mag_locked_pos = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else (global_position + Vector3(_facing * 4.5, 0.85, 0.0))
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()
	boss_feedback.emit("红激光磁钳锁定！RB/B+RB/RT 挣脱 或 B+LB 重弹反（6–8 伤 + 断 1 梁）！", Color(1.0, 0.28, 0.22))


func _player_is_burst_escaping() -> bool:
	if _player_ref == null or not is_instance_valid(_player_ref):
		return false
	if _player_ref is EevoPlayer:
		var ep := _player_ref as EevoPlayer
		if ep.current_state in [EevoPlayer.MoveState.DASH, EevoPlayer.MoveState.IRON_JET, EevoPlayer.MoveState.SWING]:
			return true
		if ep.velocity.length() >= MAG_ESCAPE_SPEED_THRESHOLD:
			return true
	return false


func _tick_mag_clamp_lock(delta: float) -> void:
	_face_player()
	if _player_is_burst_escaping():
		# 挣脱成功 → 磁钳砸向挣脱前锁定位置（自动碾碎 CRACKED 梁！）
		mag_clamp_escape_count += 1
		state = BossState.MAG_CLAMP_STRIKE
		_state_timer = MAG_STRIKE_DUR
		is_telegraphing = false
		is_parryable = true
		attack_weight = &"heavy"
		_mag_clamp_resolved = true
		last_mag_clamp_impact_x = _mag_locked_pos.x
		mag_clamp_slammed.emit(_mag_locked_pos.x, false)
		camera_shake_requested.emit(0.32, 0.18)
		if audio_chime != null:
			audio_chime.play_iron_clang()
		boss_feedback.emit("挣脱红激光锁定！磁钳砸空震碎地面裂梁！", Color(0.56, 0.96, 0.92))
		return

	if _player_ref != null and is_instance_valid(_player_ref):
		# 慢走/普通跳无法甩脱红激光！
		_mag_locked_pos = _mag_locked_pos.lerp(Vector3(_player_ref.global_position.x, maxf(0.65, _player_ref.global_position.y), 0.0), minf(1.0, delta * 9.5))

	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.MAG_CLAMP_STRIKE
		_state_timer = MAG_STRIKE_DUR
		is_telegraphing = false
		is_parryable = true
		attack_weight = &"heavy"


func _tick_mag_clamp_strike(delta: float) -> void:
	if not _mag_clamp_resolved:
		_mag_clamp_resolved = true
		last_mag_clamp_impact_x = _mag_locked_pos.x
		# 若玩家在落钳瞬间正开着重钟 B+LB，也支持中距重弹反！
		if _player_ref != null and is_instance_valid(_player_ref) and _player_ref is EevoPlayer:
			var ep := _player_ref as EevoPlayer
			var near_lock: bool = absf(ep.global_position.x - _mag_locked_pos.x) <= 2.3 and ep.global_position.y <= 3.2
			if near_lock and float(ep.get("_parry_window_timer")) > 0.0 and ep.get_active_parry_tier() == &"heavy":
				ep.gain_overcharge(1)
				ep.collect_energy_orb(ep.max_normal_energy)
				on_heavy_parried(ep.global_position, Vector3.UP)
				return
			if near_lock and not _mag_clamp_did_hit_player:
				_mag_clamp_did_hit_player = true
				var push_x: float = signf(ep.global_position.x - global_position.x)
				if absf(push_x) < 0.1:
					push_x = -1.0
				ep.take_damage(1, Vector3(push_x, 0.55, 0.0), &"mag_clamp")
		mag_clamp_slammed.emit(_mag_locked_pos.x, false)
		camera_shake_requested.emit(0.38, 0.22)
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()

	_state_timer -= delta
	if _state_timer <= 0.0:
		is_parryable = false
		attack_weight = &"light"
		_enter_patrol(0.95 if phase == 2 else 1.25)


## 招式 2：近身夹钳轻挥（0 耗 LB 轻弹反 → 1.35s 眩晕飞帽）
func start_rivet_swing() -> void:
	if is_defeated or npc_mode:
		return
	state = BossState.RIVET_SWING_TELEGRAPH
	_state_timer = SWING_TELEGRAPH_P2 if phase == 2 else SWING_TELEGRAPH_P1
	_swing_did_strike = false
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"light"
	_face_player()
	boss_feedback.emit("监工挥钳（白金闪环）：轻按 LB 弹反眩晕 1.35s！", Color(1.0, 0.90, 0.38))


func _tick_swing_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.RIVET_SWING_SLAM
		_state_timer = 0.26
		is_telegraphing = false
		is_parryable = false
		if not _swing_did_strike:
			_swing_did_strike = true
			var hit_c: Vector3 = global_position + Vector3(_facing * 1.9, 1.45, 0.0)
			swing_hit_check.emit(hit_c, Vector2(1.75, 1.45))
			camera_shake_requested.emit(0.24, 0.14)
			if audio_chime != null:
				audio_chime.play_iron_clang()


func _tick_swing_slam(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_patrol(0.88 if phase == 2 else 1.15)


## 招式 3：慢速可吞热铆钉齐射（D-87：仅单按 LB 可吞入 D-60 时停，反吐 4 HP！）
func start_shear_bolt_volley() -> void:
	if is_defeated or npc_mode:
		return
	state = BossState.VOLLEY_TELEGRAPH
	_state_timer = VOLLEY_TELEGRAPH_DUR
	_volley_left = 3 if phase == 2 else 2
	_volley_gap_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	_face_player()
	boss_feedback.emit("热铆钉齐射！仅单按 LB 吞弹（B+LB 仅挡碎不捕获）！", Color(0.56, 0.94, 0.98))


func _tick_volley_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.VOLLEY_FIRE
		_volley_gap_timer = 0.0


func _tick_volley_fire(delta: float) -> void:
	_volley_gap_timer -= delta
	if _volley_gap_timer <= 0.0 and _volley_left > 0:
		_volley_left -= 1
		_volley_gap_timer = 0.34
		_spawn_hot_rivet()
	if _volley_left <= 0 and _volley_gap_timer <= -0.18:
		_enter_patrol(0.95 if phase == 2 else 1.25)


func _spawn_hot_rivet() -> EnemyProjectile:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return null
	var origin: Vector3 = global_position + Vector3(_facing * 1.28, 1.55, 0.0)
	var target_pos: Vector3
	if _player_ref != null and is_instance_valid(_player_ref):
		target_pos = Vector3(_player_ref.global_position.x, clampf(_player_ref.global_position.y + 0.12, 0.78, 3.8), 0.0)
	else:
		target_pos = origin + Vector3(_facing * 6.0, 0.0, 0.0)
	var dir: Vector3 = target_pos - origin
	dir.z = 0.0
	if dir.length_squared() < 0.04:
		dir = Vector3(_facing, 0.0, 0.0)
	dir = dir.normalized()

	var proj := EnemyProjectile.new()
	proj.name = "HotRivetProjectile"
	proj.owner_enemy = self
	proj.can_parry = true
	proj.can_swallow = true
	proj.damage = 4
	proj.set_meta("fired_by_boss", true)
	proj.set_meta("is_hot_rivet", true)

	var shape_node := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.30
	shape_node.shape = sph
	proj.add_child(shape_node)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.08
	cyl.bottom_radius = 0.24
	cyl.height = 0.72
	orb.mesh = cyl
	orb.rotation = Vector3(0.0, 0.0, atan2(dir.y, dir.x) - PI * 0.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.72, 0.24)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.54, 0.14)
	mat.emission_energy_multiplier = 2.4
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	proj.global_position = origin
	var spd: float = VOLLEY_SPEED_P2 if phase == 2 else VOLLEY_SPEED_P1
	proj.velocity = dir * spd
	volley_shots_fired += 1
	if audio_chime != null:
		audio_chime.play_whip_slash()
	projectile_spawned.emit(proj)
	return proj


## 招式 4：STEAM_DROP 重踩释放不可弹反低空波（can_parry=false，只能跳 A；自动碾碎 CRACKED 梁！）
func start_steam_drop() -> void:
	if is_defeated or npc_mode:
		return
	state = BossState.STEAM_DROP_TELEGRAPH
	_state_timer = STEAM_TELEGRAPH_P2 if phase == 2 else STEAM_TELEGRAPH_P1
	_steam_did_drop = false
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	boss_feedback.emit("蒸汽重踩！低空震波不可弹反（只能跳 A）！", Color(0.84, 0.94, 1.0))


func _tick_steam_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.STEAM_DROP_SLAM
		_state_timer = 0.34
		if not _steam_did_drop:
			_steam_did_drop = true
			_spawn_steam_waves()
			steam_drop_triggered.emit(global_position, phase >= 2)
			camera_shake_requested.emit(0.34, 0.20)
			if audio_chime != null:
				audio_chime.play_beetle_ear_slam()


func _tick_steam_slam(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_patrol(0.88 if phase == 2 else 1.15)


func _spawn_steam_waves() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var spd: float = 10.6 if phase == 2 else 8.6
	for dir_x in [-1.0, 1.0]:
		var w := BossGroundWave.new()
		w.name = "SteamWave_%s" % ("L" if dir_x < 0.0 else "R")
		w.can_parry = false
		w.can_swallow = false
		w.position = Vector3(global_position.x + dir_x * 1.15, 0.0, 0.0)
		parent_node.add_child(w)
		w.setup_wave(dir_x, spd, self, ARENA_MIN_X - 3.6, ARENA_MAX_X + 3.0)
		projectile_spawned.emit(w)


## 招式 5：REPAIR_WELD 焊接补槽（打断 → 晕 1.3s 且梁弹出为 CRACKED；挥空砸地碎裂梁）
func start_repair_weld(preferred_slot_idx: int = -1) -> void:
	if is_defeated or npc_mode:
		return
	if not _has_open_slot_for_weld or not _has_spare_source_for_weld:
		state = BossState.REPAIR_WELD_CHANNEL
		_weld_target_slot = -1
		_weld_target_x = global_position.x
		_state_timer = 0.45
		boss_feedback.emit("焊接挥空砸桥！", Color(1.0, 0.72, 0.34))
		return
	var chosen: Dictionary = _open_slot_candidates[0]
	var found_pref: bool = false
	for cand in _open_slot_candidates:
		if int(cand.get("slot", -1)) == preferred_slot_idx:
			chosen = cand
			found_pref = true
			break
	if not found_pref:
		var best_d: float = 999.0
		for cand in _open_slot_candidates:
			var d: float = absf(float(cand.get("x", 0.0)) - global_position.x)
			if d < best_d:
				best_d = d
				chosen = cand
	_weld_target_slot = int(chosen.get("slot", -1))
	_weld_target_x = float(chosen.get("x", 0.0))
	state = BossState.REPAIR_WELD_MOVE
	_state_timer = 1.6
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"


func _tick_weld_move(delta: float) -> void:
	var dx: float = _weld_target_x - global_position.x
	if absf(dx) > 0.35:
		_facing = 1.0 if dx > 0.0 else -1.0
		var spd: float = 7.4 if phase == 2 else 5.8
		global_position.x += _facing * spd * delta
		_state_timer -= delta
		if _state_timer > 0.0:
			return
	state = BossState.REPAIR_WELD_CHANNEL
	_state_timer = WELD_CHANNEL_P2 if phase == 2 else WELD_CHANNEL_P1
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"light"
	boss_feedback.emit("监工正在焊接补梁！X/J 或弹反打断（不扣灯且晕 1.3s）！", Color(1.0, 0.78, 0.24))


func _tick_weld_channel(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		is_telegraphing = false
		is_parryable = false
		if _weld_target_slot >= 0 and _has_spare_source_for_weld:
			weld_completed_count += 1
			var slot_idx: int = _weld_target_slot
			_weld_target_slot = -1
			repair_weld_completed.emit(slot_idx)
		else:
			_weld_target_slot = -1
			repair_weld_whiffed.emit(global_position)
		_enter_patrol(0.68 if phase == 2 else 1.05)


func interrupt_repair_weld() -> bool:
	if state != BossState.REPAIR_WELD_CHANNEL and state != BossState.REPAIR_WELD_MOVE:
		return false
	var slot_idx: int = _weld_target_slot
	_weld_target_slot = -1
	weld_interrupted_count += 1
	is_telegraphing = false
	is_parryable = false
	apply_stun(WELD_INTERRUPT_STUN, Vector3.ZERO)
	pop_foreman_cap(signf(global_position.x))
	repair_weld_interrupted.emit(slot_idx, global_position)
	boss_feedback.emit("打断焊接！梁弹出为裂梁（不扣灯），监工眩晕 1.3s！", Color(0.56, 0.98, 0.80))
	return true


## 招式 6：RALLY_WHISTLE（左架释放栓被拉断立即触发：召 2 小工 + 催动 MAG_CLAMP！）
func trigger_rally_whistle() -> void:
	if is_defeated or npc_mode:
		return
	state = BossState.RALLY_WHISTLE
	_state_timer = 0.62
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	pending_rally_mag_clamp = true
	rally_whistle_count += 1
	pop_foreman_cap(0.0)
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()
	rally_whistle_triggered.emit()
	boss_feedback.emit("拉断释放栓激怒监工！吹哨增援 2 小工并催动红激光磁钳！", Color(1.0, 0.42, 0.22))


func _tick_rally_whistle(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		pending_rally_mag_clamp = false
		start_mag_clamp(true)


func _tick_stunned(delta: float) -> void:
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	attack_weight = &"light"
	_state_timer = maxf(0.0, _state_timer - delta)
	if stun_timer <= 0.0:
		_enter_patrol(0.75 if phase == 2 else 1.0)


func _tick_phase_transition(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		if stun_timer > 0.0:
			state = BossState.STUNNED
			is_telegraphing = false
			is_parryable = false
		else:
			_enter_patrol(0.72)


func _enter_patrol(wait_sec: float) -> void:
	if is_defeated or npc_mode:
		return
	state = BossState.PATROL
	_patrol_timer = wait_sec
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	attack_weight = &"light"


func _face_player() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		var dx: float = _player_ref.global_position.x - global_position.x
		if absf(dx) > 0.15:
			_facing = 1.0 if dx > 0.0 else -1.0


# ── EevoPlayer 鸭子类型契约接口 ──

func get_attack_weight() -> StringName:
	return attack_weight


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)


func get_hit_half_extents() -> Vector2:
	return Vector2(1.30, 1.65)


func allows_safe_bounce() -> bool:
	return not npc_mode and not is_defeated


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 9.8, "grant_overcharge": true}


func apply_stun(duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated or permanently_defeated or npc_mode:
		return
	var capped: float = duration
	if _ultimate_stun_cap_frame == Engine.get_physics_frames():
		capped = minf(capped, ULTIMATE_STUN_CAP)
	stun_timer = maxf(stun_timer, capped)
	state = BossState.STUNNED
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	if capped >= 1.0:
		pop_foreman_cap(signf(global_position.x))


func on_parried(player_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if is_defeated or permanently_defeated or npc_mode:
		return
	if parry_tier == &"heavy" and attack_weight == &"heavy":
		on_heavy_parried(player_pos, Vector3.UP)
		return
	if state == BossState.REPAIR_WELD_CHANNEL or state == BossState.REPAIR_WELD_MOVE:
		interrupt_repair_weld()
		return
	if state == BossState.RIVET_SWING_TELEGRAPH or state == BossState.RIVET_SWING_SLAM:
		swing_parried_count += 1
		boss_feedback.emit("轻 LB 弹反成功！工头帽弹飞，眩晕 %.2fs！" % SWING_PARRY_STUN, Color(0.46, 0.98, 0.88))
	apply_stun(SWING_PARRY_STUN, Vector3.ZERO)
	pop_foreman_cap(signf(global_position.x - player_pos.x))
	camera_shake_requested.emit(0.24, 0.14)


## B+LB 重弹反 MAG_CLAMP：弹回焊臂 → 6(P1)/8(P2) HP + 1.3(P1)/1.6(P2)s 晕 + 固定震断 1 梁！
func on_heavy_parried(player_pos: Vector3, _aim_dir: Vector3 = Vector3.UP) -> void:
	if is_defeated or permanently_defeated or npc_mode:
		return
	var is_p2: bool = (phase >= 2)
	var dmg: int = MAG_DEFLECT_DMG_P2 if is_p2 else MAG_DEFLECT_DMG_P1
	var stun_sec: float = MAG_DEFLECT_STUN_P2 if is_p2 else MAG_DEFLECT_STUN_P1
	mag_clamp_deflect_count += 1
	last_mag_clamp_damage = dmg
	last_mag_clamp_stun = stun_sec
	_mag_clamp_resolved = true
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	attack_weight = &"light"
	pop_foreman_cap(signf(global_position.x - player_pos.x))

	take_damage(dmg, Vector3.UP, false, true, &"mag_clamp_deflect")
	if not is_defeated and not npc_mode and hp > 0:
		stun_timer = maxf(stun_timer, stun_sec)
		if state != BossState.PHASE_TRANSITION:
			state = BossState.STUNNED
			_state_timer = stun_sec
	mag_clamp_slammed.emit(global_position.x, true)
	mag_clamp_deflected.emit(global_position, dmg, stun_sec)
	hitstop_requested.emit(0.08)
	camera_shake_requested.emit(0.46, 0.24)
	boss_feedback.emit("B+LB 重弹反磁钳！-%d HP + 晕 %.1fs + 震断 1 梁！" % [dmg, stun_sec], Color(1.0, 0.86, 0.24))


func take_damage(amount: int, _hit_dir: Vector3, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if amount <= 0 or is_defeated or permanently_defeated or npc_mode or state == BossState.PHASE_TRANSITION:
		return false
	if not ignore_cooldown and _hit_cooldown > 0.0:
		return false

	var is_stunned_now: bool = (state == BossState.STUNNED or stun_timer > 0.0)
	var is_ultimate: bool = hit_source in [&"ultimate_shockwave", &"ultimate_cannon", &"ultimate_meteor"]
	var final_dmg: int = amount
	if is_ultimate:
		final_dmg = ULTIMATE_DMG
		_ultimate_stun_cap_frame = Engine.get_physics_frames()
	elif hit_source == &"whip":
		final_dmg = 2
	elif hit_source == &"swallow_shot":
		final_dmg = 4 # 2× Boss 反吐倍率
	elif hit_source in [&"iron_ball", &"iron_jet", &"orange_bounce", &"orange_parry_boost"]:
		final_dmg = 3 if is_stunned_now else 2
	elif hit_source == &"stomp" and is_stunned_now:
		final_dmg = 3

	var prev_hp: int = hp
	hp = maxi(0, hp - final_dmg)
	_hit_cooldown = 0.14
	_hurt_flash_timer = 0.16

	if not _tanky_hint_shown and hit_source == &"whip" and hp > 150:
		_tanky_hint_shown = true
		boss_feedback.emit("监工护甲极厚 (220 HP)！清光 7 盏断料灯可直接收编，比硬磨更快！", Color(1.0, 0.86, 0.42))

	# 若正在焊接补梁，被 X/J 或 LT/Q 击中立刻打断并弹梁为 CRACKED（不扣灯！）
	if (hit_source == &"whip" or is_ultimate) and (state == BossState.REPAIR_WELD_CHANNEL or state == BossState.REPAIR_WELD_MOVE) and hp > 0:
		interrupt_repair_weld()

	# 110 HP 硬锁二阶段（防止跳过 P2）
	if phase == 1 and prev_hp > PHASE_2_THRESHOLD and hp <= PHASE_2_THRESHOLD and hp > 0 and not _phase2_triggered:
		hp = PHASE_2_THRESHOLD
		enter_phase_2()

	if is_ultimate and hp > 0 and state != BossState.PHASE_TRANSITION:
		apply_stun(ULTIMATE_STUN_CAP, Vector3.ZERO)
	elif cause_stun and hp > 0 and state != BossState.PHASE_TRANSITION and hit_source != &"mag_clamp_deflect":
		apply_stun(0.75, Vector3.ZERO)
	elif hit_source == &"swallow_shot" and hp > 0 and state != BossState.PHASE_TRANSITION:
		apply_stun(0.75, Vector3.ZERO)

	hp_changed.emit(hp, max_hp, phase)
	if hp <= 0 and not _hp_zero_emitted:
		_hp_zero_emitted = true
		is_telegraphing = false
		is_parryable = false
		hp_zero_reached.emit()
	return true


func enter_phase_2() -> void:
	if _phase2_triggered or is_defeated or npc_mode:
		return
	_phase2_triggered = true
	phase = 2
	state = BossState.PHASE_TRANSITION
	_state_timer = 0.62
	is_telegraphing = false
	is_parryable = false
	phase_changed.emit(2)
	camera_shake_requested.emit(0.42, 0.24)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	boss_feedback.emit("二阶段！焊接与液压加速 · 磁钳反伤 8 HP · 释放栓 #2 解锁！", Color(1.0, 0.44, 0.20))


## 结局 1：战斗击破（COMBAT_SLAY）
func enter_combat_defeated() -> void:
	if is_defeated or npc_mode:
		return
	is_defeated = true
	permanently_defeated = true
	state = BossState.COMBAT_DEFEATED
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	stun_timer = 0.0
	_hide_combat_vfx()
	remove_from_group(&"enemies")
	remove_from_group(&"bosses")
	if _collider != null:
		_collider.set_deferred("disabled", true)
	hp_changed.emit(0, max_hp, phase)
	defeated_signal.emit()
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
		audio_chime.play_jackpot_chime()


## 结局 2：断料停战（SABOTAGE_SPARE，含同帧双 KO 决胜）→ 存活、戴回工头帽、转友好 NPC_IDLE！
func enter_npc_spare() -> void:
	if npc_mode or is_defeated:
		return
	npc_mode = true
	is_defeated = false
	permanently_defeated = true
	hp = maxi(1, hp)
	state = BossState.NPC_IDLE
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	stun_timer = 0.0
	attack_weight = &"light"
	_hide_combat_vfx()
	remove_from_group(&"enemies")
	remove_from_group(&"bosses")
	add_to_group(&"npcs")
	if _collider != null:
		_collider.set_deferred("disabled", true)
	hp_changed.emit(hp, max_hp, phase)
	npc_mode_entered.emit()
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
		audio_chime.play_save_bell()


func _hide_combat_vfx() -> void:
	if _mag_laser != null:
		_mag_laser.visible = false
	if _mag_clamp_head != null:
		_mag_clamp_head.visible = false
	if _swing_flash_ring != null:
		_swing_flash_ring.visible = false
	if _weld_spark_mesh != null:
		_weld_spark_mesh.visible = false
	if _stun_stars != null:
		_stun_stars.visible = false


func force_retry_reset() -> void:
	hp = MAX_HP
	max_hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	npc_mode = false
	is_telegraphing = false
	is_parryable = false
	is_grabbed = false
	is_flung = false
	stun_timer = 0.0
	attack_weight = &"light"
	_phase2_triggered = false
	_tanky_hint_shown = false
	_hp_zero_emitted = false
	_ultimate_stun_cap_frame = -1
	_move_index = 0
	_weld_target_slot = -1
	_hit_cooldown = 0.0
	_hurt_flash_timer = 0.0
	mag_clamp_deflect_count = 0
	mag_clamp_escape_count = 0
	swing_parried_count = 0
	volley_shots_fired = 0
	weld_completed_count = 0
	weld_interrupted_count = 0
	rally_whistle_count = 0
	hat_pop_count = 0
	last_mag_clamp_damage = 0
	last_mag_clamp_stun = 0.0
	pending_rally_mag_clamp = false
	_hat_offset_y = 0.0
	_hat_offset_x = 0.0
	_hat_vel_y = 0.0
	_hat_vel_x = 0.0
	_hat_rot_z = 0.0
	_hat_spin_z = 0.0
	_hat_airborne = false
	_hat_resting_on_floor = false
	_steam_puff_timer = 0.0
	global_position = _home_pos
	_facing = -1.0
	if not is_in_group(&"enemies"):
		add_to_group(&"enemies")
	if not is_in_group(&"bosses"):
		add_to_group(&"bosses")
	if is_in_group(&"npcs"):
		remove_from_group(&"npcs")
	if _collider != null:
		_collider.set_deferred("disabled", false)
	if _npc_prompt_label != null:
		_npc_prompt_label.visible = false
	_hide_combat_vfx()
	_enter_patrol(0.85)
	hp_changed.emit(hp, max_hp, phase)
	_apply_visual_state()


func get_state_label() -> String:
	match state:
		BossState.DORMANT:
			return "待机监工"
		BossState.PATROL:
			return "巡视桥面"
		BossState.MAG_CLAMP_LOCK:
			return "红激光磁钳锁定（RB逃/B+LB反）"
		BossState.MAG_CLAMP_STRIKE:
			return "磁钳重砸！"
		BossState.RIVET_SWING_TELEGRAPH:
			return "夹钳蓄挥（轻 LB 晕 1.35s）"
		BossState.RIVET_SWING_SLAM:
			return "夹钳横挥！"
		BossState.VOLLEY_TELEGRAPH, BossState.VOLLEY_FIRE:
			return "热铆钉齐射（单 LB 吞弹）"
		BossState.STEAM_DROP_TELEGRAPH, BossState.STEAM_DROP_SLAM:
			return "重踩蒸汽波（跳 A）"
		BossState.REPAIR_WELD_MOVE, BossState.REPAIR_WELD_CHANNEL:
			return "焊接补梁中（可打断）"
		BossState.RALLY_WHISTLE:
			return "吹哨增援！（召 2 小工）"
		BossState.STUNNED:
			return "眩晕弹帽！"
		BossState.PHASE_TRANSITION:
			return "二阶段加速中"
		BossState.COMBAT_DEFEATED:
			return "已击破停机"
		BossState.NPC_IDLE:
			return "友好停战（NPC）"
	return "巡视桥面"


func _apply_visual_state() -> void:
	if _body_pivot == null:
		return
	_body_pivot.scale = Vector3.ONE
	_body_pivot.rotation = Vector3.ZERO
	_body_pivot.position = Vector3(0.0, 1.62, 0.0)


func _update_visuals(delta: float) -> void:
	if _body_pivot == null:
		return
	var target_yaw: float = 0.24 if _facing >= 0.0 else -0.24
	_body_pivot.rotation.y = lerpf(_body_pivot.rotation.y, target_yaw, minf(1.0, delta * 9.0))

	if _iron_mat != null:
		if _hurt_flash_timer > 0.0:
			_iron_mat.albedo_color = Color(0.95, 0.94, 0.90)
		elif npc_mode:
			_iron_mat.albedo_color = Color(0.22, 0.34, 0.36)
		elif phase == 2:
			_iron_mat.albedo_color = Color(0.22, 0.20, 0.23)
		else:
			_iron_mat.albedo_color = Color(0.16, 0.23, 0.26)

	if _lamp_mat != null:
		if npc_mode:
			_lamp_mat.albedo_color = Color(0.42, 0.96, 0.78)
			_lamp_mat.emission = Color(0.26, 0.88, 0.68)
			_lamp_mat.emission_energy_multiplier = 1.6
		elif is_defeated:
			_lamp_mat.albedo_color = Color(0.18, 0.20, 0.22)
			_lamp_mat.emission_energy_multiplier = 0.0
		elif state == BossState.MAG_CLAMP_LOCK or state == BossState.MAG_CLAMP_STRIKE:
			_lamp_mat.albedo_color = Color(1.0, 0.22, 0.16)
			_lamp_mat.emission = Color(1.0, 0.16, 0.10)
			_lamp_mat.emission_energy_multiplier = 4.2 + 1.4 * sin(_anim_time * 32.0)
		elif state == BossState.RIVET_SWING_TELEGRAPH:
			_lamp_mat.albedo_color = Color(1.0, 0.96, 0.38)
			_lamp_mat.emission = Color(1.0, 0.88, 0.22)
			_lamp_mat.emission_energy_multiplier = 3.4
		else:
			_lamp_mat.albedo_color = Color(1.0, 0.86, 0.38)
			_lamp_mat.emission = Color(1.0, 0.72, 0.18)
			_lamp_mat.emission_energy_multiplier = 2.0

	# MAG_CLAMP 红激光束
	if _mag_laser != null:
		var show_laser: bool = (state == BossState.MAG_CLAMP_LOCK)
		_mag_laser.visible = show_laser
		if show_laser:
			var p0: Vector3 = global_position + Vector3(_facing * 1.4, 1.95, 0.55)
			var p1: Vector3 = Vector3(_mag_locked_pos.x, maxf(0.6, _mag_locked_pos.y), 0.55)
			var diff: Vector3 = p1 - p0
			_mag_laser.global_position = (p0 + p1) * 0.5
			_mag_laser.scale = Vector3(maxf(0.2, diff.length()), 1.0, 1.0)
			_mag_laser.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))
			_mag_laser_mat.albedo_color = Color(1.0, 0.12, 0.10, 0.76 + 0.22 * sin(_anim_time * 38.0))

	if _mag_clamp_head != null:
		var show_head: bool = (state == BossState.MAG_CLAMP_STRIKE)
		_mag_clamp_head.visible = show_head
		if show_head:
			_mag_clamp_head.global_position = Vector3(_mag_locked_pos.x, 0.45 + maxf(0.0, _state_timer) * 6.5, 0.45)

	if _swing_flash_ring != null:
		var show_ring: bool = (state == BossState.RIVET_SWING_TELEGRAPH)
		_swing_flash_ring.visible = show_ring
		if show_ring:
			var sc: float = 0.92 + 0.14 * sin(_anim_time * 22.0)
			_swing_flash_ring.scale = Vector3(sc, sc, sc)

	if _weld_spark_mesh != null:
		var show_weld: bool = (state == BossState.REPAIR_WELD_CHANNEL)
		_weld_spark_mesh.visible = show_weld
		if show_weld:
			var wsc: float = 0.65 + 0.55 * absf(sin(_anim_time * 42.0))
			_weld_spark_mesh.scale = Vector3(wsc, wsc, wsc)

	# 弹帽白蒸汽团动画
	for i in range(_steam_puffs.size()):
		var pf: MeshInstance3D = _steam_puffs[i]
		pf.visible = _steam_puff_timer > 0.0
		if pf.visible:
			var frac: float = 1.0 - (_steam_puff_timer / 0.42)
			pf.position.y = 1.66 + frac * 1.15
			var ps: float = lerpf(0.6, 1.55, frac)
			pf.scale = Vector3(ps, ps, ps)

	# 躯干姿态
	var target_scale := Vector3.ONE
	var target_y: float = 1.62
	var target_tilt: float = 0.0
	if is_defeated:
		target_scale = Vector3(1.06, 0.78, 1.04)
		target_y = 1.08
		target_tilt = 0.24
	elif npc_mode:
		target_scale = Vector3(1.02, 0.90, 1.0)
		target_y = 1.38 + sin(_anim_time * 1.8) * 0.04
	elif state == BossState.STEAM_DROP_TELEGRAPH:
		target_scale = Vector3(0.96, 1.12, 1.0)
		target_y = 2.02
	elif state == BossState.REPAIR_WELD_CHANNEL:
		target_scale = Vector3(1.04, 0.88, 1.0)
		target_y = 1.44
	elif state == BossState.STUNNED:
		target_tilt = sin(_anim_time * 18.0) * 0.10

	_body_pivot.scale = _body_pivot.scale.lerp(target_scale, minf(1.0, delta * 12.0))
	_body_pivot.position.y = lerpf(_body_pivot.position.y, target_y, minf(1.0, delta * 12.0))
	_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, target_tilt, minf(1.0, delta * 10.0))

	if _foreman_cap != null:
		_foreman_cap.position = Vector3(_hat_offset_x, 1.62 + _hat_offset_y, 0.0)
		_foreman_cap.rotation.z = _hat_rot_z

	# 双臂动作
	var arm_l_rot: float = sin(_anim_time * 2.8) * 0.10
	var arm_r_rot: float = -arm_l_rot
	if state == BossState.RIVET_SWING_TELEGRAPH:
		arm_l_rot = -1.35
		arm_r_rot = 1.15
	elif state == BossState.RIVET_SWING_SLAM:
		arm_l_rot = 1.45
		arm_r_rot = -1.25
	elif state == BossState.MAG_CLAMP_LOCK:
		arm_r_rot = -0.88
	elif state == BossState.MAG_CLAMP_STRIKE:
		arm_r_rot = 1.15
	elif state == BossState.REPAIR_WELD_CHANNEL:
		arm_l_rot = 0.65 + sin(_anim_time * 24.0) * 0.14
	elif is_defeated:
		arm_l_rot = 0.72
		arm_r_rot = -0.72
	elif npc_mode:
		arm_l_rot = 0.42
		arm_r_rot = -0.42

	if _clamp_arm_l != null:
		_clamp_arm_l.rotation.z = lerpf(_clamp_arm_l.rotation.z, arm_l_rot, minf(1.0, delta * 14.0))
	if _clamp_arm_r != null:
		_clamp_arm_r.rotation.z = lerpf(_clamp_arm_r.rotation.z, arm_r_rot, minf(1.0, delta * 14.0))

	var leg_amp: float = 0.34 if (state == BossState.PATROL or state == BossState.REPAIR_WELD_MOVE) else 0.0
	if _leg_l != null:
		_leg_l.rotation.z = sin(_anim_time * 9.0) * leg_amp
	if _leg_r != null:
		_leg_r.rotation.z = -sin(_anim_time * 9.0) * leg_amp

	if _stun_stars != null:
		var show_stars: bool = (state == BossState.STUNNED and not is_defeated and not npc_mode)
		_stun_stars.visible = show_stars
		if show_stars:
			_stun_stars.rotation.y += delta * 6.0
