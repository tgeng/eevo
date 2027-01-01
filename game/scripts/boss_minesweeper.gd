class_name BossMinesweeper
extends CharacterBody3D

## C-06 / W-1 合体版实时扫雷 Boss：「测绘铜蟹」（F10 原型）
## 独立老物件人设（D-29）：八角黄铜经纬仪螃蟹 + 2 只圆规钳 + 背负小红旗雷达 + 6 条黄铜节肢
##
## 血量与转阶段：76 HP = 38 + 38 硬锁转阶段
## - P1 (76 -> 39)：晴空海图沙盘常规巡逻、投掷滚动小浮雷（可 LB 吞弹）、圆规横剪（轻 LB 弹反）、蓄力重钳冲撞（B+LB 踹进雷阵！）
## - P2 (38 -> 0)：拉响「真空海雾警报」，开启铜轨骨传导（玩家按 Y 发声呐波短暂透亮周围 1 格暗雷 1.2s！）
##
## 输出闭环：
## - X/J 挥鞭打本体：固定 2 HP
## - LB 吞弹 / 哑钟拆雷反吐（D-60）：4 HP + 短晕 0.9s
## - B/F 黑铁球撞击：3 HP
## - B+LB 重钟顶飞冲刺铜蟹踹入雷阵：首雷 9 HP + 相邻连锁 +6 HP/颗（9 + 6*n！）
## - 严守 D-68：Boss 自己巡逻踩过未插旗暗雷 = 0 伤！必须经玩家 B+LB 踹入或 Y 插红旗锁定才算伤！

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal vacuum_alarm_triggered
signal kicked_into_mines_started(launch_vel: Vector3)
signal defeated_signal
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)

enum BossState {
	PATROL,
	LOB_MINE_TELEGRAPH,
	LOB_MINE_FIRE,
	SCISSOR_TELEGRAPH,
	SCISSOR_ACTIVE,
	HEAVY_TELEGRAPH,
	HEAVY_CHARGE,
	KICKED_INTO_MINES,
	STUNNED,
	VACUUM_ALARM,
	DEFEATED,
}

const MAX_HP: int = 76
const PHASE_2_THRESHOLD: int = 38

# 场地内界（晴空海图沙盘厅 28.0m × 16.0m，留出 Boss 碰撞半宽边距）
const ARENA_MIN_X: float = -12.6
const ARENA_MAX_X: float = 12.6
const ARENA_MIN_Y: float = 0.0
const ARENA_MAX_Y: float = 14.2
const HIT_CENTER_OFFSET_Y: float = 0.95

# 非重冲穿插节奏表（重冲占比克制，给足玩家翻砖 / 插旗 / 挥鞭 / 轻弹反窗口）
const MOVE_CYCLE: Array[StringName] = [
	&"LOB_MINE",
	&"SCISSOR",
	&"HEAVY_CHARGE",
	&"LOB_MINE",
	&"HEAVY_CHARGE",
	&"SCISSOR",
]

# 招式时长与速度常量
const PATROL_SPEED_P1: float = 3.6
const PATROL_SPEED_P2: float = 4.5
const SCISSOR_TELEGRAPH_P1: float = 0.62
const SCISSOR_TELEGRAPH_P2: float = 0.52
const SCISSOR_SPEED: float = 11.8
const HEAVY_TELEGRAPH_P1: float = 0.95
const HEAVY_TELEGRAPH_P2: float = 0.80
const HEAVY_CHARGE_SPEED_P1: float = 19.5
const HEAVY_CHARGE_SPEED_P2: float = 22.8
const KICK_LAUNCH_SPEED: float = 22.5
const KICK_MAX_DURATION: float = 1.65
const KICK_GRAVITY: float = 7.5
const NORMAL_GRAVITY: float = 30.0
const FLOAT_MINE_SPEED: float = 7.8

# 对外鸭子类型契约（供 EevoPlayer 直接识别）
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
var player_launched: bool = false

var state: BossState = BossState.PATROL
var audio_chime: AudioChime = null

var _player_ref: Node3D = null
var _arena_ctrl: Node = null
var _facing: float = -1.0
var _state_timer: float = 0.0
var _move_idx: int = 0
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _anim_time: float = 0.0
var _lob_shots_left: int = 0
var _lob_shot_cd: float = 0.0
var _kick_timer: float = 0.0
var _kick_wall_bounces: int = 0
var _charge_dir: float = -1.0
var _spawn_pos: Vector3 = Vector3(5.5, 0.0, 0.0)
var _popup_font: SystemFont = null

# 纯几何模型子节点
var _model_root: Node3D = null
var _shell_mat: StandardMaterial3D = null
var _trim_mat: StandardMaterial3D = null
var _eye_mat: StandardMaterial3D = null
var _claw_l_pivot: Node3D = null
var _claw_r_pivot: Node3D = null
var _radar_mast: Node3D = null
var _needle_pivot: Node3D = null
var _legs: Array[Node3D] = []
var _telegraph_crest: Label3D = null
var _kicked_aura: MeshInstance3D = null
var _base_shell_color: Color = Color(0.84, 0.65, 0.28)
var _base_trim_color: Color = Color(0.18, 0.42, 0.46)


func _ready() -> void:
	add_to_group(&"enemies")
	axis_lock_linear_z = true
	_spawn_pos = global_position
	_init_popup_font()
	_build_collision_and_model()
	_refresh_visual_state(0.016)
	hp_changed.emit(hp, max_hp, phase)


func set_player_ref(p: Node3D) -> void:
	_player_ref = p


func set_arena_controller(ctrl: Node) -> void:
	_arena_ctrl = ctrl


func get_attack_weight() -> StringName:
	return attack_weight


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)


func get_hit_half_extents() -> Vector2:
	return Vector2(1.28, 0.96)


func allows_safe_bounce() -> bool:
	return true


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 9.8, "grant_overcharge": true}


func get_state_label() -> String:
	match state:
		BossState.PATROL:
			return "测绘巡逻"
		BossState.LOB_MINE_TELEGRAPH, BossState.LOB_MINE_FIRE:
			return "投掷浮雷 (LB 吞弹!)"
		BossState.SCISSOR_TELEGRAPH, BossState.SCISSOR_ACTIVE:
			return "圆规横剪 (轻 LB 弹反!)"
		BossState.HEAVY_TELEGRAPH, BossState.HEAVY_CHARGE:
			return "重钳冲撞 (B+LB 踹进雷阵!)"
		BossState.KICKED_INTO_MINES:
			return "轰飞滑行撞雷!"
		BossState.STUNNED:
			return "震晕破防!"
		BossState.VACUUM_ALARM:
			return "真空海雾警报!"
		BossState.DEFEATED:
			return "收钳休眠（灯塔指路）"
	return "待机"


func _init_popup_font() -> void:
	_popup_font = SystemFont.new()
	_popup_font.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])


## 构建「测绘铜蟹」纯几何复古模型：八角黄铜经纬仪 + 双圆规钳 + 背负小红旗雷达 + 6 节肢
func _build_collision_and_model() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = Vector3(2.3, 1.8, 1.4)
		col.shape = box
		col.position = Vector3(0.0, 0.90, 0.0)
		add_child(col)

	if get_node_or_null("ModelRoot") != null:
		return

	_model_root = Node3D.new()
	_model_root.name = "ModelRoot"
	add_child(_model_root)

	_shell_mat = StandardMaterial3D.new()
	_shell_mat.albedo_color = _base_shell_color
	_shell_mat.metallic = 0.72
	_shell_mat.roughness = 0.28

	_trim_mat = StandardMaterial3D.new()
	_trim_mat.albedo_color = _base_trim_color
	_trim_mat.metallic = 0.45
	_trim_mat.roughness = 0.42

	var ivory_mat := StandardMaterial3D.new()
	ivory_mat.albedo_color = Color(0.95, 0.93, 0.85)
	ivory_mat.roughness = 0.45

	var red_flag_mat := StandardMaterial3D.new()
	red_flag_mat.albedo_color = Color(0.86, 0.22, 0.16)
	red_flag_mat.roughness = 0.55
	red_flag_mat.emission_enabled = true
	red_flag_mat.emission = Color(0.82, 0.22, 0.14)
	red_flag_mat.emission_energy_multiplier = 0.35

	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(0.18, 0.85, 0.82)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(0.20, 0.90, 0.88)
	_eye_mat.emission_energy_multiplier = 1.6

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.24, 0.29, 0.34)
	steel_mat.metallic = 0.82
	steel_mat.roughness = 0.25

	# 1. 八角黄铜经纬仪主体外壳
	var shell := MeshInstance3D.new()
	var shell_mesh := CylinderMesh.new()
	shell_mesh.top_radius = 0.98
	shell_mesh.bottom_radius = 1.15
	shell_mesh.height = 0.86
	shell_mesh.radial_segments = 8
	shell.mesh = shell_mesh
	shell.position = Vector3(0.0, 0.92, 0.0)
	shell.rotation.z = 0.0
	shell.set_surface_override_material(0, _shell_mat)
	_model_root.add_child(shell)

	# 底座青铜度盘圈
	var base_ring := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 1.24
	base_mesh.bottom_radius = 1.18
	base_mesh.height = 0.18
	base_mesh.radial_segments = 8
	base_ring.mesh = base_mesh
	base_ring.position = Vector3(0.0, 0.48, 0.0)
	base_ring.set_surface_override_material(0, _trim_mat)
	_model_root.add_child(base_ring)

	# 顶置经纬仪玻璃圆罩
	var dome := MeshInstance3D.new()
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 0.56
	dome_mesh.height = 0.62
	dome.mesh = dome_mesh
	dome.position = Vector3(0.0, 1.38, 0.0)
	dome.set_surface_override_material(0, _eye_mat)
	_model_root.add_child(dome)

	# 正面象牙白罗盘仪表盘 + 旋转铜指针
	var dial := MeshInstance3D.new()
	var dial_mesh := CylinderMesh.new()
	dial_mesh.top_radius = 0.52
	dial_mesh.bottom_radius = 0.52
	dial_mesh.height = 0.12
	dial_mesh.radial_segments = 16
	dial.mesh = dial_mesh
	dial.rotation.x = deg_to_rad(90.0)
	dial.position = Vector3(0.0, 0.92, 0.98)
	dial.set_surface_override_material(0, ivory_mat)
	_model_root.add_child(dial)

	_needle_pivot = Node3D.new()
	_needle_pivot.position = Vector3(0.0, 0.92, 1.08)
	_model_root.add_child(_needle_pivot)
	var needle := MeshInstance3D.new()
	var n_box := BoxMesh.new()
	n_box.size = Vector3(0.08, 0.44, 0.06)
	needle.mesh = n_box
	needle.position = Vector3(0.0, 0.12, 0.0)
	needle.set_surface_override_material(0, red_flag_mat)
	_needle_pivot.add_child(needle)

	# 2. 两只圆规钳（左/右分节黄铜圆规臂 + 尖钢脚）
	_claw_l_pivot = _create_compass_claw(-1.0, _shell_mat, steel_mat, red_flag_mat)
	_claw_r_pivot = _create_compass_claw(1.0, _shell_mat, steel_mat, red_flag_mat)
	_model_root.add_child(_claw_l_pivot)
	_model_root.add_child(_claw_r_pivot)

	# 3. 背负小红旗雷达桅杆
	_radar_mast = Node3D.new()
	_radar_mast.position = Vector3(0.0, 1.62, -0.18)
	_model_root.add_child(_radar_mast)

	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.045
	pole_mesh.bottom_radius = 0.065
	pole_mesh.height = 1.05
	pole.mesh = pole_mesh
	pole.position = Vector3(0.0, 0.46, 0.0)
	pole.set_surface_override_material(0, steel_mat)
	_radar_mast.add_child(pole)

	var dish := MeshInstance3D.new()
	var dish_mesh := TorusMesh.new()
	dish_mesh.inner_radius = 0.22
	dish_mesh.outer_radius = 0.30
	dish.mesh = dish_mesh
	dish.position = Vector3(0.0, 0.56, 0.14)
	dish.rotation.x = deg_to_rad(30.0)
	dish.set_surface_override_material(0, _shell_mat)
	_radar_mast.add_child(dish)

	var flag := MeshInstance3D.new()
	var flag_mesh := PrismMesh.new()
	flag_mesh.size = Vector3(0.46, 0.58, 0.08)
	flag.mesh = flag_mesh
	flag.rotation.z = deg_to_rad(-90.0)
	flag.position = Vector3(0.30, 0.88, 0.0)
	flag.set_surface_override_material(0, red_flag_mat)
	_radar_mast.add_child(flag)

	# 4. 6 条黄铜螃蟹节肢
	_legs.clear()
	for side in [-1.0, 1.0]:
		for i in range(3):
			var leg_pivot := Node3D.new()
			leg_pivot.position = Vector3(side * (0.98 + 0.08 * i), 0.48, -0.25 + float(i) * 0.25)
			var leg_mesh := MeshInstance3D.new()
			var l_box := BoxMesh.new()
			l_box.size = Vector3(0.56, 0.14, 0.14)
			leg_mesh.mesh = l_box
			leg_mesh.position = Vector3(side * 0.26, -0.18, 0.0)
			leg_mesh.rotation.z = -side * deg_to_rad(38.0)
			leg_mesh.set_surface_override_material(0, steel_mat)
			leg_pivot.add_child(leg_mesh)
			_model_root.add_child(leg_pivot)
			_legs.append(leg_pivot)

	# 5. 头顶蓄力提示标签（轻 LB / 重 [B+LB]）
	_telegraph_crest = Label3D.new()
	_telegraph_crest.text = ""
	_telegraph_crest.font_size = 42
	_telegraph_crest.pixel_size = 0.012
	_telegraph_crest.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_telegraph_crest.no_depth_test = true
	_telegraph_crest.outline_size = 8
	_telegraph_crest.outline_modulate = Color(0.08, 0.08, 0.10, 0.95)
	_telegraph_crest.position = Vector3(0.0, 2.85, 0.35)
	if _popup_font != null:
		_telegraph_crest.font = _popup_font
	add_child(_telegraph_crest)

	# 6. 被 B+LB 重钟轰飞进雷阵时的亮青金光环
	_kicked_aura = MeshInstance3D.new()
	var aura_mesh := TorusMesh.new()
	aura_mesh.inner_radius = 1.38
	aura_mesh.outer_radius = 1.62
	_kicked_aura.mesh = aura_mesh
	_kicked_aura.position = Vector3(0.0, 0.95, 0.0)
	_kicked_aura.rotation.x = deg_to_rad(90.0)
	var aura_mat := StandardMaterial3D.new()
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.albedo_color = Color(0.32, 0.96, 1.0, 0.88)
	aura_mat.emission_enabled = true
	aura_mat.emission = Color(1.0, 0.82, 0.24)
	aura_mat.emission_energy_multiplier = 3.0
	_kicked_aura.set_surface_override_material(0, aura_mat)
	_kicked_aura.visible = false
	add_child(_kicked_aura)


func _create_compass_claw(side: float, brass_mat: Material, steel_mat: Material, tip_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(side * 1.05, 0.95, 0.42)

	var upper_arm := MeshInstance3D.new()
	var ub := BoxMesh.new()
	ub.size = Vector3(0.76, 0.14, 0.16)
	upper_arm.mesh = ub
	upper_arm.position = Vector3(side * 0.36, 0.16, 0.0)
	upper_arm.rotation.z = side * deg_to_rad(22.0)
	upper_arm.set_surface_override_material(0, brass_mat)
	pivot.add_child(upper_arm)

	var lower_arm := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.76, 0.14, 0.16)
	lower_arm.mesh = lb
	lower_arm.position = Vector3(side * 0.36, -0.16, 0.0)
	lower_arm.rotation.z = -side * deg_to_rad(22.0)
	lower_arm.set_surface_override_material(0, steel_mat)
	pivot.add_child(lower_arm)

	var tip := MeshInstance3D.new()
	var tip_cone := CylinderMesh.new()
	tip_cone.top_radius = 0.0
	tip_cone.bottom_radius = 0.09
	tip_cone.height = 0.28
	tip.mesh = tip_cone
	tip.rotation.z = -side * deg_to_rad(90.0)
	tip.position = Vector3(side * 0.78, -0.16, 0.0)
	tip.set_surface_override_material(0, tip_mat)
	pivot.add_child(tip)

	return pivot


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	stun_timer = maxf(0.0, stun_timer - delta)

	if state == BossState.DEFEATED:
		velocity = velocity.move_toward(Vector3.ZERO, 14.0 * delta)
		global_position.y = maxf(ARENA_MIN_Y, global_position.y - 12.0 * delta)
		_refresh_visual_state(delta)
		return

	# 面朝玩家（重冲/被轰飞期间锁定方向）
	if _player_ref != null and is_instance_valid(_player_ref) and state in [BossState.PATROL, BossState.LOB_MINE_TELEGRAPH, BossState.SCISSOR_TELEGRAPH, BossState.HEAVY_TELEGRAPH]:
		var dx: float = _player_ref.global_position.x - global_position.x
		if absf(dx) > 0.25:
			_facing = 1.0 if dx > 0.0 else -1.0

	match state:
		BossState.PATROL:
			_tick_patrol(delta)
		BossState.LOB_MINE_TELEGRAPH:
			_tick_lob_telegraph(delta)
		BossState.LOB_MINE_FIRE:
			_tick_lob_fire(delta)
		BossState.SCISSOR_TELEGRAPH:
			_tick_scissor_telegraph(delta)
		BossState.SCISSOR_ACTIVE:
			_tick_scissor_active(delta)
		BossState.HEAVY_TELEGRAPH:
			_tick_heavy_telegraph(delta)
		BossState.HEAVY_CHARGE:
			_tick_heavy_charge(delta)
		BossState.KICKED_INTO_MINES:
			_tick_kicked_into_mines(delta)
		BossState.STUNNED:
			_tick_stunned(delta)
		BossState.VACUUM_ALARM:
			_tick_vacuum_alarm(delta)

	_apply_arena_motion(delta)
	_refresh_visual_state(delta)


func _tick_patrol(delta: float) -> void:
	is_telegraphing = false
	is_parryable = false
	player_launched = false
	is_flung = false
	attack_weight = &"light"
	var spd: float = PATROL_SPEED_P2 if phase == 2 else PATROL_SPEED_P1
	var desired_dir: float = _facing
	if _player_ref != null and is_instance_valid(_player_ref):
		var dist: float = absf(_player_ref.global_position.x - global_position.x)
		# 保持舒适的 4~7m 交战距离，既方便鞭击也留出掀砖空间
		if dist < 3.6:
			desired_dir = -_facing * 0.65
		elif dist > 7.5:
			desired_dir = _facing
		else:
			desired_dir = _facing * 0.45
	velocity.x = move_toward(velocity.x, desired_dir * spd, 18.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_choose_next_move()


func _choose_next_move() -> void:
	var move_name: StringName = MOVE_CYCLE[_move_idx % MOVE_CYCLE.size()]
	_move_idx += 1
	match move_name:
		&"LOB_MINE":
			_enter_state(BossState.LOB_MINE_TELEGRAPH, 0.52)
			is_telegraphing = true
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
		&"SCISSOR":
			attack_weight = &"light"
			is_telegraphing = true
			is_parryable = true
			_charge_dir = _facing
			_enter_state(BossState.SCISSOR_TELEGRAPH, SCISSOR_TELEGRAPH_P2 if phase == 2 else SCISSOR_TELEGRAPH_P1)
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
		&"HEAVY_CHARGE":
			attack_weight = &"heavy"
			is_telegraphing = true
			is_parryable = true
			_charge_dir = _facing
			_enter_state(BossState.HEAVY_TELEGRAPH, HEAVY_TELEGRAPH_P2 if phase == 2 else HEAVY_TELEGRAPH_P1)
			boss_feedback.emit("重钳蓄力冲撞！看准 [B+LB] 把它踹进红旗雷阵！", Color(1.0, 0.72, 0.24))
			if audio_chime != null:
				audio_chime.play_brass_band_snap()


func _tick_lob_telegraph(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_lob_shots_left = 2 if phase == 2 else 1
		_lob_shot_cd = 0.0
		_enter_state(BossState.LOB_MINE_FIRE, 0.85)


func _tick_lob_fire(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
	_lob_shot_cd -= delta
	if _lob_shots_left > 0 and _lob_shot_cd <= 0.0:
		_spawn_rolling_float_mine()
		_lob_shots_left -= 1
		_lob_shot_cd = 0.34
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.PATROL, 1.35 if phase == 2 else 1.75)


func _spawn_rolling_float_mine() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := EnemyProjectile.new()
	proj.name = "FloatingSeaMine"
	proj.owner_enemy = self
	proj.can_swallow = true
	proj.hit_source = &"swallow_shot"

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.42
	col.shape = sph
	proj.add_child(col)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var m := SphereMesh.new()
	m.radius = 0.40
	m.height = 0.80
	orb.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.32, 0.22)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.46, 0.16)
	mat.emission_energy_multiplier = 2.0
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	# 小黄铜铆钉装饰圈，一眼辨认是浮雷子弹
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.36
	tm.outer_radius = 0.44
	ring.mesh = tm
	ring.rotation.x = deg_to_rad(90.0)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.88, 0.72, 0.30)
	bmat.metallic = 0.75
	ring.set_surface_override_material(0, bmat)
	proj.add_child(ring)

	parent_node.add_child(proj)
	var aim_x: float = _facing
	if _player_ref != null and is_instance_valid(_player_ref):
		aim_x = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
	proj.global_position = Vector3(global_position.x + aim_x * 1.15, maxf(1.05, global_position.y + 0.95), 0.0)
	proj.velocity = Vector3(aim_x * (FLOAT_MINE_SPEED + (1.2 if phase == 2 else 0.0)), 0.0, 0.0)
	if audio_chime != null:
		audio_chime.play_bounce_boing()


func _tick_scissor_telegraph(delta: float) -> void:
	velocity.x = move_toward(velocity.x, -_charge_dir * 1.6, 16.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.SCISSOR_ACTIVE, 0.34)
		velocity.x = _charge_dir * SCISSOR_SPEED


func _tick_scissor_active(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		is_telegraphing = false
		is_parryable = false
		_enter_state(BossState.PATROL, 1.30 if phase == 2 else 1.70)


func _tick_heavy_telegraph(delta: float) -> void:
	# 蓄力微微后撤提醒玩家按 B+LB
	velocity.x = move_toward(velocity.x, -_charge_dir * 1.8, 16.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.HEAVY_CHARGE, 0.95)
		var spd: float = HEAVY_CHARGE_SPEED_P2 if phase == 2 else HEAVY_CHARGE_SPEED_P1
		velocity = Vector3(_charge_dir * spd, 0.0, 0.0)


func _tick_heavy_charge(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0 or global_position.x <= ARENA_MIN_X + 0.2 or global_position.x >= ARENA_MAX_X - 0.2:
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"
		velocity.x *= 0.25
		_enter_state(BossState.PATROL, 1.45 if phase == 2 else 1.95)


func _tick_kicked_into_mines(delta: float) -> void:
	_kick_timer -= delta
	velocity.y -= KICK_GRAVITY * delta
	if _kick_timer <= 0.0:
		player_launched = false
		is_flung = false
		_enter_state(BossState.STUNNED, 1.15)


func _tick_stunned(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		player_launched = false
		is_flung = false
		_enter_state(BossState.PATROL, 1.10)


func _tick_vacuum_alarm(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.PATROL, 1.25)


func _apply_arena_motion(delta: float) -> void:
	if state != BossState.KICKED_INTO_MINES:
		if global_position.y > ARENA_MIN_Y:
			velocity.y -= NORMAL_GRAVITY * delta
		elif velocity.y < 0.0:
			velocity.y = 0.0

	global_position += velocity * delta
	global_position.z = 0.0

	if global_position.x < ARENA_MIN_X:
		global_position.x = ARENA_MIN_X
		if state == BossState.KICKED_INTO_MINES:
			velocity.x = absf(velocity.x) * 0.85
			_kick_wall_bounces += 1
		else:
			velocity.x = maxf(0.0, velocity.x)
	elif global_position.x > ARENA_MAX_X:
		global_position.x = ARENA_MAX_X
		if state == BossState.KICKED_INTO_MINES:
			velocity.x = -absf(velocity.x) * 0.85
			_kick_wall_bounces += 1
		else:
			velocity.x = minf(0.0, velocity.x)

	if global_position.y < ARENA_MIN_Y:
		global_position.y = ARENA_MIN_Y
		if state == BossState.KICKED_INTO_MINES and velocity.y < -2.0:
			velocity.y = absf(velocity.y) * 0.72
		else:
			velocity.y = maxf(0.0, velocity.y)
	elif global_position.y > ARENA_MAX_Y:
		global_position.y = ARENA_MAX_Y
		if state == BossState.KICKED_INTO_MINES:
			velocity.y = -absf(velocity.y) * 0.78
		else:
			velocity.y = minf(0.0, velocity.y)


func _enter_state(next_state: BossState, duration: float) -> void:
	state = next_state
	_state_timer = duration
	if next_state == BossState.STUNNED:
		stun_timer = duration
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"
	elif next_state == BossState.KICKED_INTO_MINES:
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"
		player_launched = true
		is_flung = true
		_kick_timer = duration
		_kick_wall_bounces = 0
	elif next_state != BossState.SCISSOR_TELEGRAPH and next_state != BossState.SCISSOR_ACTIVE and next_state != BossState.HEAVY_TELEGRAPH and next_state != BossState.HEAVY_CHARGE:
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"


## ★ B+LB 重钟顶飞冲刺铜蟹 → 狠狠踹向玩家选定方向 / 最近的红旗雷阵！
func on_heavy_parried(player_pos: Vector3, aim_dir: Vector3 = Vector3.RIGHT) -> void:
	if is_defeated or permanently_defeated:
		return
	var launch_dir := Vector3(aim_dir.x, aim_dir.y, 0.0)
	if launch_dir.length_squared() < 0.01:
		var side: float = 1.0 if global_position.x >= player_pos.x else -1.0
		launch_dir = Vector3(side, 0.35, 0.0)
	launch_dir = launch_dir.normalized()

	# 向场景询问是否微微牵引到玩家标好的红旗雷阵（让 B+LB 踹进雷阵手感超爽）
	if _arena_ctrl != null and _arena_ctrl.has_method("get_preferred_mine_kick_dir"):
		launch_dir = _arena_ctrl.call("get_preferred_mine_kick_dir", get_hit_center(), launch_dir) as Vector3

	velocity = launch_dir.normalized() * KICK_LAUNCH_SPEED
	_enter_state(BossState.KICKED_INTO_MINES, KICK_MAX_DURATION)
	kicked_into_mines_started.emit(velocity)
	_spawn_boss_popup("踹入雷阵!", Color(1.0, 0.90, 0.28))
	boss_feedback.emit("重钟爆踹！测绘铜蟹失控撞向海图雷阵！", Color(1.0, 0.88, 0.26))
	camera_shake_requested.emit(0.42, 0.24)
	hitstop_requested.emit(0.06)


## 轻 LB 弹反成功（圆规横剪）→ 震晕 1.2s；若误在重冲时传入 heavy 则转交重钟踹飞
func on_parried(player_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if is_defeated or permanently_defeated:
		return
	if parry_tier == &"heavy" and (state == BossState.HEAVY_TELEGRAPH or state == BossState.HEAVY_CHARGE):
		on_heavy_parried(player_pos, Vector3(1.0 if global_position.x >= player_pos.x else -1.0, 0.32, 0.0))
		return
	velocity = Vector3.ZERO
	_enter_state(BossState.STUNNED, 1.20)
	_spawn_boss_popup("弹反震晕!", Color(0.55, 0.96, 1.0))
	boss_feedback.emit("轻 LB 弹反成功！铜蟹震晕 1.2s！", Color(0.52, 0.95, 1.0))


## 被雷阵连爆后结束轰飞并短晕弹跳
func on_mine_chain_blast(chain_count: int, total_dmg: int, blast_origin: Vector3) -> void:
	if is_defeated or permanently_defeated:
		return
	var away_x: float = 1.0 if global_position.x >= blast_origin.x else -1.0
	velocity = Vector3(away_x * 6.5, 9.5, 0.0)
	player_launched = false
	is_flung = false
	if state != BossState.VACUUM_ALARM and state != BossState.DEFEATED:
		_enter_state(BossState.STUNNED, 1.35)
	_spawn_boss_popup("连爆 ×%d! -%d" % [chain_count, total_dmg], Color(1.0, 0.42, 0.18))
	camera_shake_requested.emit(minf(0.65, 0.30 + 0.10 * float(chain_count)), 0.28)
	hitstop_requested.emit(0.06)


## 外部大招 stun（不覆盖败北、真空警报与踹飞态）
func apply_stun(duration: float, knock_dir: Vector3) -> void:
	if is_defeated or permanently_defeated or state == BossState.VACUUM_ALARM or state == BossState.KICKED_INTO_MINES:
		return
	velocity.x = signf(knock_dir.x) * 4.5 if absf(knock_dir.x) > 0.05 else velocity.x
	_enter_state(BossState.STUNNED, maxf(stun_timer, duration))


## 统一伤害结算（严守 38 + 38 硬锁转阶段！）
func apply_damage_with_phase_lock(amount: int, _source: StringName = &"") -> int:
	if amount <= 0 or is_defeated or permanently_defeated or state == BossState.VACUUM_ALARM:
		return 0
	_hurt_flash_timer = 0.14
	var old_hp: int = hp
	if phase == 1 and hp - amount <= PHASE_2_THRESHOLD:
		hp = PHASE_2_THRESHOLD
		phase = 2
		var locked_dealt: int = old_hp - hp
		_enter_state(BossState.VACUUM_ALARM, 1.15)
		hp_changed.emit(hp, max_hp, phase)
		phase_changed.emit(phase)
		vacuum_alarm_triggered.emit()
		_spawn_boss_popup("真空海雾!", Color(0.42, 0.94, 1.0))
		boss_feedback.emit("P2 真空海雾警报！铜轨骨传导开启：按 Y 发声呐波透亮周围 1 格暗雷 1.2s！（硬锁 38 HP）", Color(0.44, 0.92, 1.0))
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()
		return locked_dealt

	hp = maxi(0, hp - amount)
	var dealt: int = old_hp - hp
	hp_changed.emit(hp, max_hp, phase)
	if hp <= 0:
		_enter_defeated()
	return dealt


## 鸭子类型受击接口：X/J 挥鞭固定 2 HP、吞弹反吐 4 HP + 短晕、黑铁球撞击 3 HP
func take_damage(amount: int, hit_dir: Vector3, _cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated or permanently_defeated or state == BossState.VACUUM_ALARM:
		return false
	if _hit_cooldown > 0.0 and not ignore_cooldown:
		return false

	var final_dmg: int = amount
	if hit_source == &"whip":
		final_dmg = 2
		_hit_cooldown = 0.18
	elif hit_source == &"swallow_shot":
		final_dmg = 4
		_hit_cooldown = 0.12
		if state != BossState.KICKED_INTO_MINES:
			_enter_state(BossState.STUNNED, 0.90)
	elif hit_source == &"iron_ball" or hit_source == &"iron_jet":
		final_dmg = 3
		_hit_cooldown = 0.28
	else:
		_hit_cooldown = 0.12

	var dealt: int = apply_damage_with_phase_lock(final_dmg, hit_source)
	if dealt > 0:
		if state != BossState.KICKED_INTO_MINES and state != BossState.DEFEATED and state != BossState.VACUUM_ALARM:
			velocity.x += signf(hit_dir.x) * 2.2
		_spawn_boss_popup("-%d" % dealt, Color(1.0, 0.90, 0.44))
		return true
	return false


func _enter_defeated() -> void:
	is_defeated = true
	permanently_defeated = true
	is_telegraphing = false
	is_parryable = false
	player_launched = false
	is_flung = false
	velocity = Vector3.ZERO
	_enter_state(BossState.DEFEATED, 0.0)
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
	defeated_signal.emit()
	_spawn_boss_popup("已收钳安眠", Color(0.54, 0.98, 0.72))
	boss_feedback.emit("「测绘铜蟹」收起圆规钳安详歇息！雷达改作指路灯塔！（按 R 可重打）", Color(0.56, 0.98, 0.72))


## D-72 / T 键脱战复位（保留 permanently_defeated！）
func escape_reset() -> void:
	velocity = Vector3.ZERO
	global_position = _spawn_pos
	player_launched = false
	is_flung = false
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	if permanently_defeated:
		is_defeated = true
		hp = 0
		_enter_state(BossState.DEFEATED, 0.0)
		hp_changed.emit(hp, max_hp, phase)
		return
	hp = MAX_HP
	phase = 1
	is_defeated = false
	_move_idx = 0
	_enter_state(BossState.PATROL, 1.35)
	hp_changed.emit(hp, max_hp, phase)


## R 键彻底重打复位（清空 permanently_defeated，回到 P1 满血 76/76）
func full_retry_reset() -> void:
	permanently_defeated = false
	is_defeated = false
	hp = MAX_HP
	phase = 1
	velocity = Vector3.ZERO
	global_position = _spawn_pos
	player_launched = false
	is_flung = false
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	_hit_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_move_idx = 0
	_enter_state(BossState.PATROL, 1.35)
	hp_changed.emit(hp, max_hp, phase)


func _refresh_visual_state(delta: float) -> void:
	if _model_root == null:
		return
	# 受击闪白 & 蓄力红金变色
	if _shell_mat != null:
		if _hurt_flash_timer > 0.0:
			_shell_mat.albedo_color = Color(1.0, 0.96, 0.85)
			_shell_mat.emission_enabled = true
			_shell_mat.emission = Color(1.0, 0.88, 0.45)
			_shell_mat.emission_energy_multiplier = 1.6
		elif state == BossState.HEAVY_TELEGRAPH or state == BossState.HEAVY_CHARGE:
			_shell_mat.albedo_color = Color(0.96, 0.36, 0.16)
			_shell_mat.emission_enabled = true
			_shell_mat.emission = Color(1.0, 0.32, 0.12)
			_shell_mat.emission_energy_multiplier = 1.2
		elif state == BossState.SCISSOR_TELEGRAPH or state == BossState.SCISSOR_ACTIVE:
			_shell_mat.albedo_color = Color(0.98, 0.82, 0.24)
			_shell_mat.emission_enabled = true
			_shell_mat.emission = Color(1.0, 0.80, 0.20)
			_shell_mat.emission_energy_multiplier = 0.9
		elif state == BossState.DEFEATED:
			_shell_mat.albedo_color = Color(0.66, 0.60, 0.44)
			_shell_mat.emission_enabled = false
		else:
			_shell_mat.albedo_color = _base_shell_color
			_shell_mat.emission_enabled = false

	# 顶部玻璃罩灯色（P2 真空偏青蓝，败北转暖金灯塔）
	if _eye_mat != null:
		if state == BossState.DEFEATED:
			_eye_mat.albedo_color = Color(1.0, 0.86, 0.40)
			_eye_mat.emission = Color(1.0, 0.82, 0.34)
			_eye_mat.emission_energy_multiplier = 2.0 + 0.4 * sin(_anim_time * 2.2)
		elif phase == 2:
			_eye_mat.albedo_color = Color(0.32, 0.92, 1.0)
			_eye_mat.emission = Color(0.24, 0.86, 1.0)
			_eye_mat.emission_energy_multiplier = 2.4
		else:
			_eye_mat.albedo_color = Color(0.18, 0.85, 0.82)
			_eye_mat.emission = Color(0.20, 0.90, 0.88)
			_eye_mat.emission_energy_multiplier = 1.4

	# 旋转雷达桅杆与罗盘指针
	if _radar_mast != null:
		var rad_spd: float = 0.4 if state == BossState.DEFEATED else (6.5 if state == BossState.STUNNED else (3.6 if phase == 2 else 1.8))
		_radar_mast.rotation.y += rad_spd * delta
	if _needle_pivot != null:
		_needle_pivot.rotation.z = sin(_anim_time * 2.4) * 0.45 if state != BossState.DEFEATED else 0.0

	# 圆规钳张合动作
	if _claw_l_pivot != null and _claw_r_pivot != null:
		var claw_ang: float = 0.0
		if state == BossState.SCISSOR_TELEGRAPH:
			claw_ang = 0.55
		elif state == BossState.SCISSOR_ACTIVE:
			claw_ang = -0.35
		elif state == BossState.HEAVY_TELEGRAPH or state == BossState.HEAVY_CHARGE:
			claw_ang = 0.42
		elif state == BossState.DEFEATED:
			claw_ang = -0.45
		else:
			claw_ang = 0.12 * sin(_anim_time * 4.0)
		_claw_l_pivot.rotation.z = lerpf(_claw_l_pivot.rotation.z, -claw_ang, minf(1.0, delta * 14.0))
		_claw_r_pivot.rotation.z = lerpf(_claw_r_pivot.rotation.z, claw_ang, minf(1.0, delta * 14.0))

	# 6 条螃蟹腿步态摆动
	var walk_amp: float = clampf(absf(velocity.x) / 6.0, 0.0, 1.0) * (0.0 if state == BossState.DEFEATED else 0.24)
	for i in range(_legs.size()):
		var phase_off: float = float(i) * 1.15
		_legs[i].rotation.z = sin(_anim_time * 12.0 + phase_off) * walk_amp

	# 蓄力头顶提示符 & 踹飞光环
	if _telegraph_crest != null:
		if state == BossState.HEAVY_TELEGRAPH or state == BossState.HEAVY_CHARGE:
			_telegraph_crest.text = "[B+LB] 踹进雷阵!"
			_telegraph_crest.modulate = Color(1.0, 0.62, 0.20)
		elif state == BossState.SCISSOR_TELEGRAPH or state == BossState.SCISSOR_ACTIVE:
			_telegraph_crest.text = "[LB] 弹反!"
			_telegraph_crest.modulate = Color(1.0, 0.92, 0.32)
		elif state == BossState.VACUUM_ALARM:
			_telegraph_crest.text = "真空警报! 按 Y 声呐!"
			_telegraph_crest.modulate = Color(0.42, 0.95, 1.0)
		else:
			_telegraph_crest.text = ""

	if _kicked_aura != null:
		_kicked_aura.visible = state == BossState.KICKED_INTO_MINES
		if _kicked_aura.visible:
			_kicked_aura.rotation.z += delta * 11.0


func _spawn_boss_popup(text: String, color: Color) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 46
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.05, 0.07, 0.10, 0.95)
	lbl.modulate = color
	if _popup_font != null:
		lbl.font = _popup_font
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = Vector3(global_position.x, global_position.y + 2.55, 0.8)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.15, 0.90).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.90).set_delay(0.32)
	tw.chain().tween_callback(lbl.queue_free)
