extends Node3D

## 轨道 A 原型总控：圆形自转飞船、径向离心重力、D-18 平滑“重力永远朝下”镜头与 T 键断裂质心偏移
## - 完整展示 4 档重力带：外环常重 (~1.0g 金灰) → 中环低重 (~0.45g 暖青) → 内环微重 (~0.15g 浅青) → 核心 0.0g (熔金)
## - 按 T 键切换完好 / 断裂态：右侧船壳扇区物理分离飘向右下成为 0.0g 失重区，剩余船体质心偏移至 (-6.5, 2.0, 0.0)
## - 按 C 键切换相机转正速度；按 G 键快速传送 4 个典型测试点；按 R 键回起点；按 H 键折叠说明

const START_SPAWN: Vector3 = Vector3(0.0, -20.4, 0.0)

const OUTER_SEGMENTS: int = 48
const OUTER_THICKNESS: float = 1.6
const MID_RADIUS_PLAT: float = 14.0
const INNER_RADIUS_PLAT: float = 8.4
const DETACHED_MID_RADIUS: float = 15.6

const CAM_ROT_SPEEDS: Array[float] = [4.5, 8.5, 15.0]
const CAM_ROT_NAMES: Array[String] = ["丝滑 (4.5)", "跟手 (8.5)", "极速 (15.0)"]

@onready var player: RadialEevoPlayer = $EevoPlayer
@onready var camera: Camera3D = $Camera3D
@onready var hud_layer: CanvasLayer = $HUD

var gravity_field: RadialGravityField = RadialGravityField.new()

var _intact_hull_node: Node3D
var _detached_chunk_node: Node3D
var _guide_root: Node3D
var _core_marker_root: Node3D
var _detached_bubble_root: Node3D
var _fracture_seam_root: Node3D
var _arrows_root: Node3D
var _arrow_entries: Array[Dictionary] = []

var _cam_speed_idx: int = 1
var _warp_idx: int = 0
var _toast_timer: float = 0.0
var _quit_confirm_timer: float = 0.0
var _anim_time: float = 0.0
var _help_visible: bool = true

# 动态 HUD 引用
var _sys_font: SystemFont
var _lbl_gravity: Label
var _lbl_ship_mode: Label
var _lbl_cam_speed: Label
var _lbl_state: Label
var _lbl_toast: Label
var _energy_bar: ProgressBar
var _energy_value: Label
var _energy_badge: Label
var _energy_border: PanelContainer
var _style_energy_normal: StyleBoxFlat
var _style_energy_exhausted: StyleBoxFlat
var _style_energy_regen: StyleBoxFlat
var _help_panel: PanelContainer
var _compass_needle: ColorRect
var _compass_label: Label


func _ready() -> void:
	_init_cjk_font()
	_build_starfield_backdrop()
	_build_ship_geometry()
	_build_ring_guides_and_markers()
	_build_gravity_arrows()
	_build_hud()

	player.gravity_field = gravity_field
	player.camera_ref = camera
	player.stats_changed.connect(_refresh_hud)
	player.state_feedback.connect(_show_toast)

	player.reset_player(START_SPAWN)
	camera.position = Vector3(START_SPAWN.x, START_SPAWN.y + 2.2, 24.5)
	camera.rotation = Vector3.ZERO
	_update_field_visuals(true)
	_refresh_hud()
	_show_toast("圆形飞船原型就绪！按 A/D 绕环奔跑，按 T 键断裂偏移质心", Color(0.56, 0.90, 0.94))


func _process(delta: float) -> void:
	_anim_time += delta

	# 平滑推进右侧断裂残块的物理与视觉位移
	var target_chunk_pos: Vector3 = gravity_field.get_detached_chunk_offset()
	_detached_chunk_node.position = _detached_chunk_node.position.lerp(target_chunk_pos, minf(1.0, delta * 5.2))

	# 平滑移动同心环参考线与质心十字准星到当前质心
	var target_com: Vector3 = gravity_field.get_center_of_mass()
	_guide_root.position = _guide_root.position.lerp(target_com, minf(1.0, delta * 5.2))
	_core_marker_root.rotation.z += delta * 0.45

	# 断裂态特效呼吸闪烁
	_detached_bubble_root.visible = gravity_field.fractured
	_fracture_seam_root.visible = gravity_field.fractured
	if gravity_field.fractured:
		var pulse: float = 0.85 + 0.15 * sin(_anim_time * 3.8)
		_detached_bubble_root.scale = Vector3(pulse, pulse, 1.0)

	# 轻微浮动提示计时
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer == 0.0 and _lbl_toast != null:
			_lbl_toast.text = ""

	if _quit_confirm_timer > 0.0:
		_quit_confirm_timer = maxf(0.0, _quit_confirm_timer - delta)

	if Input.is_action_just_pressed(&"pause"):
		if _quit_confirm_timer > 0.0:
			get_tree().quit()
			return
		_quit_confirm_timer = 1.5
		_show_toast("1.5 秒内再按一次 Esc / Start 退出", Color(1.0, 0.82, 0.36))

	_update_compass_widget()


func _physics_process(delta: float) -> void:
	_update_camera(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			match ke.physical_keycode:
				KEY_T:
					toggle_fracture()
					get_viewport().set_input_as_handled()
				KEY_C:
					cycle_camera_speed()
					get_viewport().set_input_as_handled()
				KEY_G:
					cycle_warp_spot()
					get_viewport().set_input_as_handled()
				KEY_R:
					reset_to_start()
					get_viewport().set_input_as_handled()
				KEY_H:
					_help_visible = not _help_visible
					if _help_panel != null:
						_help_panel.visible = _help_visible
					get_viewport().set_input_as_handled()


## D-18 核心相机逻辑：有重力且高于 0.15g 死区时平滑转正使重力永远朝屏幕正下；0g / 残块区平滑锁住角度不乱转
func _update_camera(delta: float) -> void:
	var g: Dictionary = gravity_field.sample_gravity(player.global_position)
	var is_zero: bool = g["is_zero_g"] as bool
	var strength: float = g["strength"] as float
	var g_dir: Vector3 = g["dir"] as Vector3

	var should_align: bool = (not is_zero) and strength > RadialGravityField.CAMERA_DEADBAND_RATIO * RadialGravityField.BASE_G and g_dir.length_squared() > 0.001
	if should_align:
		var local_up: Vector3 = -g_dir.normalized()
		var target_z: float = atan2(-local_up.x, local_up.y)
		var rot_speed: float = CAM_ROT_SPEEDS[_cam_speed_idx]
		camera.rotation.z = lerp_angle(camera.rotation.z, target_z, minf(1.0, delta * rot_speed))

	# 沿当前屏幕上方微抬视线，让角色脚下地面和上方核心都处于舒适构图
	var cam_up := Vector3(camera.global_transform.basis.y.x, camera.global_transform.basis.y.y, 0.0).normalized()
	var lead: Vector3 = cam_up * 2.0 if not is_zero else Vector3.ZERO
	var desired_pos := Vector3(player.global_position.x + lead.x, player.global_position.y + lead.y, 24.5)
	camera.position = camera.position.lerp(desired_pos, minf(1.0, delta * 6.5))


## 切换船体完好态 <-> 断裂质心偏移态（T 键）
func toggle_fracture() -> void:
	var old_offset: Vector3 = gravity_field.get_detached_chunk_offset()
	gravity_field.fractured = not gravity_field.fractured
	var new_offset: Vector3 = gravity_field.get_detached_chunk_offset()

	# 若主角正好站在即将裂离/合拢的右舷扇区上，让主角平滑跟着残块走，防卡模
	var p_xy := Vector2(player.global_position.x - old_offset.x, player.global_position.y - old_offset.y)
	var p_deg: float = absf(rad_to_deg(atan2(p_xy.y, p_xy.x)))
	if p_xy.x > 11.0 and p_deg <= RadialGravityField.DETACHED_CHUNK_ANGLE_HALF_DEG + 4.0:
		var shift: Vector3 = new_offset - old_offset
		player.global_position += shift
		_detached_chunk_node.position = new_offset

	_update_field_visuals(false)
	_refresh_hud()
	if gravity_field.fractured:
		_show_toast("船体断裂！质心偏至 (-6.5, 2.0)，右舷残块进入 0.0g 失重区！", Color(1.0, 0.72, 0.30))
	else:
		_show_toast("船体合拢！质心归回 (0.0, 0.0)，全环恢复对称离心重力", Color(0.54, 0.92, 0.94))


## 循环切换画面转正速度（C 键）
func cycle_camera_speed() -> void:
	_cam_speed_idx = (_cam_speed_idx + 1) % CAM_ROT_SPEEDS.size()
	_refresh_hud()
	_show_toast("画面转正速度已切为：" + CAM_ROT_NAMES[_cam_speed_idx], Color(0.68, 0.90, 1.0))


## 快速传送测试点（G 键）：外环 → 中环 → 核心 0g → 右舷断裂残块 0g
func cycle_warp_spot() -> void:
	_warp_idx = (_warp_idx + 1) % 4
	var target := START_SPAWN
	var tip: String = ""
	match _warp_idx:
		0:
			target = START_SPAWN
			tip = "已传送：外环常重 (~0.95g)"
		1:
			target = Vector3(-12.3, 0.0, 0.0)
			tip = "已传送：中环低重 (~0.47g 暖青平台)"
		2:
			target = gravity_field.get_center_of_mass()
			tip = "已传送：核心 0.0g（自由漂浮 · 静止自动回能！）"
		3:
			if not gravity_field.fractured:
				toggle_fracture()
				_detached_chunk_node.position = gravity_field.get_detached_chunk_offset()
			target = Vector3(20.6, -1.5, 0.0)
			tip = "已传送：右舷断裂残块 0.0g（失重区）"
	player.teleport_to(target, true)
	_refresh_hud()
	_show_toast(tip, Color(1.0, 0.86, 0.38))


func reset_to_start() -> void:
	_warp_idx = 0
	player.reset_player(START_SPAWN)
	_refresh_hud()
	_show_toast("已重置到外环起点并回满能量", Color(0.56, 0.90, 0.94))


func _init_cjk_font() -> void:
	_sys_font = SystemFont.new()
	_sys_font.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])


## 构建深蓝星空与柔和星云背景，让镜头旋转时更有轨道空间参照感
func _build_starfield_backdrop() -> void:
	var bg_root := Node3D.new()
	bg_root.name = "StarfieldBackdrop"
	add_child(bg_root)

	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.09
	star_mesh.height = 0.18
	var star_mat_a := StandardMaterial3D.new()
	star_mat_a.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat_a.albedo_color = Color(0.88, 0.92, 1.0)
	var star_mat_b := StandardMaterial3D.new()
	star_mat_b.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat_b.albedo_color = Color(1.0, 0.86, 0.56)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261231
	for i in range(96):
		var s := MeshInstance3D.new()
		s.mesh = star_mesh
		var angle: float = rng.randf_range(0.0, TAU)
		var rad: float = rng.randf_range(10.0, 48.0)
		var z: float = rng.randf_range(-14.0, -5.0)
		s.position = Vector3(cos(angle) * rad, sin(angle) * rad, z)
		var sc: float = rng.randf_range(0.6, 2.1)
		s.scale = Vector3.ONE * sc
		s.material_override = star_mat_b if i % 7 == 0 else star_mat_a
		bg_root.add_child(s)

	# 飞船内部远景柔和暖光盘（G+E 阳光气氛底色）
	var backdrop_disc := MeshInstance3D.new()
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 22.8
	disc_mesh.bottom_radius = 22.8
	disc_mesh.height = 0.2
	disc_mesh.radial_segments = 64
	backdrop_disc.mesh = disc_mesh
	backdrop_disc.rotation.x = deg_to_rad(90.0)
	backdrop_disc.position = Vector3(0.0, 0.0, -2.8)
	var disc_mat := StandardMaterial3D.new()
	disc_mat.albedo_color = Color(0.085, 0.135, 0.215)
	disc_mat.roughness = 0.92
	backdrop_disc.material_override = disc_mat
	bg_root.add_child(backdrop_disc)


## 构造 22m 圆形船体（含完好主体 + 可物理分离飘离的右舷扇区）
func _build_ship_geometry() -> void:
	_intact_hull_node = Node3D.new()
	_intact_hull_node.name = "IntactHullNode"
	add_child(_intact_hull_node)

	_detached_chunk_node = Node3D.new()
	_detached_chunk_node.name = "DetachedChunkNode"
	add_child(_detached_chunk_node)

	var mat_outer := _make_mat(Color(0.20, 0.25, 0.34), 0.72, Color(0.18, 0.22, 0.30), 0.08)
	var mat_outer_trim := _make_mat(Color(0.84, 0.68, 0.34), 0.38, Color(0.92, 0.72, 0.30), 0.45)
	var mat_mid := _make_mat(Color(0.15, 0.42, 0.46), 0.58, Color(0.22, 0.68, 0.70), 0.28)
	var mat_inner := _make_mat(Color(0.32, 0.62, 0.70), 0.45, Color(0.48, 0.86, 0.94), 0.35)
	var mat_detached := _make_mat(Color(0.32, 0.24, 0.22), 0.62, Color(0.96, 0.58, 0.24), 0.32)
	var mat_spoke := _make_mat(Color(0.14, 0.20, 0.29), 0.82, Color(0.24, 0.36, 0.44), 0.05)

	# 1. 外环（48 段无缝拼接圆壁；[-22.5°, +22.5°] 归入右舷断裂残块节点！）
	var d_angle: float = TAU / float(OUTER_SEGMENTS)
	var seg_len: float = 2.0 * RadialGravityField.SHIP_OUTER_RADIUS * sin(d_angle * 0.5) * 1.07
	for i in range(OUTER_SEGMENTS):
		var angle_rad: float = -PI + (float(i) + 0.5) * d_angle
		var angle_deg: float = rad_to_deg(angle_rad)
		var is_chunk: bool = absf(angle_deg) < RadialGravityField.DETACHED_CHUNK_ANGLE_HALF_DEG + 0.6
		var parent_node: Node3D = _detached_chunk_node if is_chunk else _intact_hull_node
		var use_mat: StandardMaterial3D = mat_detached if is_chunk else mat_outer
		var r_center: float = RadialGravityField.SHIP_OUTER_RADIUS + OUTER_THICKNESS * 0.5
		_add_oriented_block(
			parent_node,
			"OuterSeg_%d" % i,
			Vector3(cos(angle_rad) * r_center, sin(angle_rad) * r_center, 0.0),
			angle_rad,
			Vector3(OUTER_THICKNESS, seg_len, 2.8),
			use_mat,
			true
		)
		# 外环内侧熔金装饰线（让奔跑轨道一眼利落清晰）
		var trim_r: float = RadialGravityField.SHIP_OUTER_RADIUS - 0.02
		_add_oriented_block(
			parent_node,
			"OuterTrim_%d" % i,
			Vector3(cos(angle_rad) * trim_r, sin(angle_rad) * trim_r, 1.32),
			angle_rad,
			Vector3(0.14, seg_len * 0.98, 0.16),
			mat_outer_trim,
			false
		)

	# 2. 外中过渡踏板（r = 18.8 金铜短台阶，让新手不用连按喷气也能轻松逐级跳上中环）
	var step_angles: Array[float] = [88.0, 152.0, 208.0, 288.0]
	for s_deg in step_angles:
		_add_arc_platform(_intact_hull_node, "StepArc_%d" % int(s_deg), 18.8, s_deg, 14.0, 0.52, 2, mat_outer_trim)

	# 3. 中环平台（~0.45–0.58g 暖青色；间断留空，方便从外环向圆心起跳穿越！）
	var mid_angles: Array[float] = [58.0, 122.0, 180.0, 238.0, 302.0]
	for a_deg in mid_angles:
		_add_arc_platform(_intact_hull_node, "MidArc_%d" % int(a_deg), MID_RADIUS_PLAT, a_deg, 32.0, 0.72, 4, mat_mid)

	# 右舷断裂残块内附带一块专属中环平台，断裂后一起飘进 0.0g 失重区
	_add_arc_platform(_detached_chunk_node, "DetachedMidArc", DETACHED_MID_RADIUS, 0.0, 24.0, 0.72, 3, mat_detached)

	# 3. 内环微重栈道（~0.18–0.24g 浅青色；四角布置，正交通道直通核心 0.0g）
	var inner_angles: Array[float] = [45.0, 135.0, 225.0, 315.0]
	for a_deg in inner_angles:
		_add_arc_platform(_intact_hull_node, "InnerArc_%d" % int(a_deg), INNER_RADIUS_PLAT, a_deg, 34.0, 0.58, 4, mat_inner)

	# 4. 远景结构辐条（无碰撞，强化旋转船体空间感）
	for k in range(4):
		var sp_ang: float = deg_to_rad(45.0 + float(k) * 90.0)
		_add_oriented_block(
			_intact_hull_node,
			"Spoke_%d" % k,
			Vector3(cos(sp_ang) * 13.0, sin(sp_ang) * 13.0, -1.9),
			sp_ang,
			Vector3(17.5, 0.58, 0.35),
			mat_spoke,
			false
		)

	# 5. 断裂接缝预警标线（仅断裂态可见）
	_fracture_seam_root = Node3D.new()
	_fracture_seam_root.name = "FractureSeamMarkers"
	_fracture_seam_root.visible = false
	_intact_hull_node.add_child(_fracture_seam_root)
	var mat_seam := _make_mat(Color(1.0, 0.56, 0.16), 0.3, Color(1.0, 0.52, 0.12), 2.2)
	for sign_y in [-1.0, 1.0]:
		var seam_ang: float = deg_to_rad(RadialGravityField.DETACHED_CHUNK_ANGLE_HALF_DEG * sign_y)
		_add_oriented_block(
			_fracture_seam_root,
			"Seam_%s" % ("Top" if sign_y > 0.0 else "Bot"),
			Vector3(cos(seam_ang) * 21.8, sin(seam_ang) * 21.8, 0.3),
			seam_ang,
			Vector3(2.4, 0.24, 2.2),
			mat_seam,
			false
		)

	# 6. 残块内 3D 提示牌
	var chunk_lbl := Label3D.new()
	chunk_lbl.text = "右舷残块\n断裂后 0.0g"
	chunk_lbl.font = _sys_font
	chunk_lbl.font_size = 44
	chunk_lbl.pixel_size = 0.015
	chunk_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	chunk_lbl.modulate = Color(1.0, 0.78, 0.36, 0.92)
	chunk_lbl.position = Vector3(17.8, 2.4, 0.4)
	_detached_chunk_node.add_child(chunk_lbl)


func _add_arc_platform(
	parent: Node3D,
	prefix: String,
	radius: float,
	center_deg: float,
	span_deg: float,
	thickness: float,
	steps: int,
	mat: StandardMaterial3D
) -> void:
	var step_rad: float = deg_to_rad(span_deg / float(steps))
	var seg_len: float = 2.0 * radius * sin(step_rad * 0.5) * 1.08
	var start_rad: float = deg_to_rad(center_deg - span_deg * 0.5)
	for i in range(steps):
		var ang: float = start_rad + (float(i) + 0.5) * step_rad
		var r_mid: float = radius + thickness * 0.5
		_add_oriented_block(
			parent,
			"%s_%d" % [prefix, i],
			Vector3(cos(ang) * r_mid, sin(ang) * r_mid, 0.0),
			ang,
			Vector3(thickness, seg_len, 2.2),
			mat,
			true
		)


func _add_oriented_block(
	parent: Node3D,
	node_name: String,
	pos: Vector3,
	rot_z: float,
	size: Vector3,
	mat: StandardMaterial3D,
	with_collision: bool
) -> Node3D:
	var holder: Node3D
	if with_collision:
		var body := StaticBody3D.new()
		body.name = node_name
		var col := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		col.shape = box_shape
		body.add_child(col)
		holder = body
	else:
		holder = Node3D.new()
		holder.name = node_name

	holder.position = pos
	holder.rotation.z = rot_z

	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_inst.mesh = box_mesh
	mesh_inst.material_override = mat
	holder.add_child(mesh_inst)

	parent.add_child(holder)
	return holder


## 构建 4 档同心参考环、当前质心十字准星与断裂残块 0.0g 边界提示圈
func _build_ring_guides_and_markers() -> void:
	_guide_root = Node3D.new()
	_guide_root.name = "GravityRingGuides"
	add_child(_guide_root)

	_add_guide_torus(_guide_root, RadialGravityField.CORE_RADIUS, 0.09, Color(1.0, 0.84, 0.34, 0.85), -0.9)
	_add_guide_torus(_guide_root, RadialGravityField.INNER_RADIUS, 0.07, Color(0.48, 0.86, 0.94, 0.62), -0.95)
	_add_guide_torus(_guide_root, RadialGravityField.MID_RADIUS, 0.08, Color(0.24, 0.72, 0.74, 0.66), -1.0)
	_add_guide_torus(_guide_root, RadialGravityField.SHIP_OUTER_RADIUS - 0.15, 0.06, Color(0.84, 0.68, 0.34, 0.45), -1.05)

	# 质心十字准星（完好时在 (0,0)，断裂时随质心滑到 (-6.5, 2.0)！）
	_core_marker_root = Node3D.new()
	_core_marker_root.name = "CenterOfMassMarker"
	_core_marker_root.position = Vector3(0.0, 0.0, -0.5)
	_guide_root.add_child(_core_marker_root)

	var mat_gold := _make_mat(Color(1.0, 0.86, 0.36), 0.25, Color(1.0, 0.82, 0.26), 2.4)
	_add_oriented_block(_core_marker_root, "CrossH", Vector3.ZERO, 0.0, Vector3(2.2, 0.12, 0.12), mat_gold, false)
	_add_oriented_block(_core_marker_root, "CrossV", Vector3.ZERO, PI * 0.5, Vector3(2.2, 0.12, 0.12), mat_gold, false)

	var core_lbl := Label3D.new()
	core_lbl.text = "质心 · 核心 0.0g"
	core_lbl.font = _sys_font
	core_lbl.font_size = 42
	core_lbl.pixel_size = 0.015
	core_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	core_lbl.modulate = Color(1.0, 0.88, 0.42, 0.95)
	core_lbl.position = Vector3(0.0, 1.5, 0.1)
	_guide_root.add_child(core_lbl)

	# 断裂残块 0.0g 边界圈（D-26 可视化！）
	_detached_bubble_root = Node3D.new()
	_detached_bubble_root.name = "DetachedZeroGBubble"
	_detached_bubble_root.position = Vector3(
		RadialGravityField.DETACHED_ZONE_CENTER.x,
		RadialGravityField.DETACHED_ZONE_CENTER.y,
		-0.75
	)
	_detached_bubble_root.visible = false
	add_child(_detached_bubble_root)
	_add_guide_torus(_detached_bubble_root, RadialGravityField.DETACHED_ZONE_RADIUS, 0.11, Color(1.0, 0.64, 0.22, 0.78), 0.0)


func _add_guide_torus(parent: Node3D, radius: float, tube: float, color: Color, z_pos: float) -> void:
	var inst := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.1, radius - tube)
	torus.outer_radius = radius + tube
	torus.rings = 72
	torus.ring_segments = 10
	inst.mesh = torus
	inst.rotation.x = deg_to_rad(90.0)
	inst.position.z = z_pos
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	inst.material_override = mat
	parent.add_child(inst)


## 在船体内部铺设一圈圈动态重力方向箭头（按 T 断裂后会实时偏转！）
func _build_gravity_arrows() -> void:
	_arrows_root = Node3D.new()
	_arrows_root.name = "GravityArrows"
	add_child(_arrows_root)

	var shaft_mesh := BoxMesh.new()
	shaft_mesh.size = Vector3(1.15, 0.11, 0.08)
	var head_mesh := CylinderMesh.new()
	head_mesh.top_radius = 0.0
	head_mesh.bottom_radius = 0.24
	head_mesh.height = 0.44
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.18
	dot_mesh.height = 0.36

	var ring_configs := [
		{"r": 6.8, "count": 8},
		{"r": 12.6, "count": 12},
		{"r": 18.6, "count": 16},
	]

	for cfg in ring_configs:
		var rad: float = cfg["r"]
		var cnt: int = cfg["count"]
		for i in range(cnt):
			var ang: float = float(i) * TAU / float(cnt)
			var pos := Vector3(cos(ang) * rad, sin(ang) * rad, -0.65)
			var entry_node := Node3D.new()
			entry_node.position = pos
			_arrows_root.add_child(entry_node)

			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(0.8, 0.7, 0.3, 0.7)

			var shaft := MeshInstance3D.new()
			shaft.mesh = shaft_mesh
			shaft.material_override = mat
			entry_node.add_child(shaft)

			var head := MeshInstance3D.new()
			head.mesh = head_mesh
			head.position = Vector3(0.68, 0.0, 0.0)
			head.rotation.z = -PI * 0.5
			head.material_override = mat
			entry_node.add_child(head)

			var dot := MeshInstance3D.new()
			dot.mesh = dot_mesh
			dot.material_override = mat
			dot.visible = false
			entry_node.add_child(dot)

			_arrow_entries.append({
				"node": entry_node,
				"pos": pos,
				"shaft": shaft,
				"head": head,
				"dot": dot,
				"mat": mat,
			})


func _update_field_visuals(snap_positions: bool) -> void:
	if snap_positions:
		_guide_root.position = gravity_field.get_center_of_mass()
		_detached_chunk_node.position = gravity_field.get_detached_chunk_offset()

	for entry in _arrow_entries:
		var pos: Vector3 = entry["pos"]
		var g: Dictionary = gravity_field.sample_gravity(pos)
		var is_zero: bool = g["is_zero_g"] as bool
		var ratio: float = g["ratio"] as float
		var dir: Vector3 = g["dir"] as Vector3
		var is_detached: bool = gravity_field.is_in_detached_zone(pos)

		var mat := entry["mat"] as StandardMaterial3D
		var col: Color = RadialGravityField.get_band_color(ratio, is_zero, is_detached)
		col.a = 0.72 if not is_zero else 0.65
		mat.albedo_color = col

		var shaft := entry["shaft"] as MeshInstance3D
		var head := entry["head"] as MeshInstance3D
		var dot := entry["dot"] as MeshInstance3D
		var node := entry["node"] as Node3D

		if is_zero:
			shaft.visible = false
			head.visible = false
			dot.visible = true
		else:
			shaft.visible = true
			head.visible = true
			dot.visible = false
			node.rotation.z = atan2(dir.y, dir.x)
			var len_scale: float = lerpf(0.55, 1.15, ratio)
			shaft.scale = Vector3(len_scale, 1.0, 1.0)
			head.position.x = 0.56 * len_scale + 0.14


func _build_hud() -> void:
	# 左上角核心读数面板
	var top_panel := PanelContainer.new()
	top_panel.name = "TopLeftPanel"
	top_panel.position = Vector2(24, 22)
	top_panel.custom_minimum_size = Vector2(470, 0)
	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.055, 0.085, 0.145, 0.84)
	bg_style.border_width_left = 2
	bg_style.border_width_top = 2
	bg_style.border_width_right = 2
	bg_style.border_width_bottom = 2
	bg_style.border_color = Color(0.32, 0.56, 0.68, 0.72)
	bg_style.corner_radius_top_left = 10
	bg_style.corner_radius_top_right = 10
	bg_style.corner_radius_bottom_right = 10
	bg_style.corner_radius_bottom_left = 10
	bg_style.content_margin_left = 16
	bg_style.content_margin_top = 12
	bg_style.content_margin_right = 16
	bg_style.content_margin_bottom = 12
	top_panel.add_theme_stylebox_override("panel", bg_style)
	hud_layer.add_child(top_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	top_panel.add_child(vbox)

	var title := _make_label("eevo · 轨道原型（径向离心重力 & 断裂质心偏移）", 17, Color(0.95, 0.84, 0.44))
	vbox.add_child(title)

	_lbl_gravity = _make_label("当前重力：0.95g ｜ 外环常重", 16, Color(0.92, 0.94, 0.98))
	vbox.add_child(_lbl_gravity)

	_lbl_ship_mode = _make_label("船体状态：完好（质心 0.0, 0.0）", 14, Color(0.56, 0.90, 0.94))
	vbox.add_child(_lbl_ship_mode)

	_lbl_cam_speed = _make_label("画面转正：跟手 (8.5) [C 切换]", 14, Color(0.80, 0.86, 0.94))
	vbox.add_child(_lbl_cam_speed)

	# 能量条（复用 D-35 / D-36 视觉反馈）
	var e_row := HBoxContainer.new()
	e_row.add_theme_constant_override("separation", 10)
	vbox.add_child(e_row)

	e_row.add_child(_make_label("能量", 14, Color(0.76, 0.88, 0.95)))

	_style_energy_normal = StyleBoxFlat.new()
	_style_energy_normal.bg_color = Color(0.06, 0.10, 0.16, 0.92)
	_style_energy_normal.border_width_left = 2
	_style_energy_normal.border_width_top = 2
	_style_energy_normal.border_width_right = 2
	_style_energy_normal.border_width_bottom = 2
	_style_energy_normal.border_color = Color(0.32, 0.62, 0.72, 0.85)
	_style_energy_normal.corner_radius_top_left = 4
	_style_energy_normal.corner_radius_top_right = 4
	_style_energy_normal.corner_radius_bottom_right = 4
	_style_energy_normal.corner_radius_bottom_left = 4

	_style_energy_exhausted = _style_energy_normal.duplicate() as StyleBoxFlat
	_style_energy_exhausted.border_color = Color(0.95, 0.34, 0.28, 1.0)
	_style_energy_regen = _style_energy_normal.duplicate() as StyleBoxFlat
	_style_energy_regen.border_color = Color(0.38, 0.94, 0.96, 1.0)

	_energy_border = PanelContainer.new()
	_energy_border.add_theme_stylebox_override("panel", _style_energy_normal)
	e_row.add_child(_energy_border)

	_energy_bar = ProgressBar.new()
	_energy_bar.custom_minimum_size = Vector2(220, 18)
	_energy_bar.show_percentage = false
	_energy_bar.max_value = 100.0
	_energy_bar.value = 100.0
	_energy_border.add_child(_energy_bar)

	_energy_value = _make_label("100", 14, Color(0.92, 0.95, 1.0))
	e_row.add_child(_energy_value)

	_energy_badge = _make_label("", 13, Color(0.45, 0.94, 0.96))
	_energy_badge.visible = false
	vbox.add_child(_energy_badge)

	_lbl_state = _make_label("状态：待机", 14, Color(0.84, 0.90, 0.96))
	vbox.add_child(_lbl_state)

	_lbl_toast = _make_label("", 14, Color(1.0, 0.86, 0.40))
	vbox.add_child(_lbl_toast)

	# 右上角微型“世界重力朝向指南针”（直观证明镜头确实跟着重力转正！）
	var compass_panel := PanelContainer.new()
	compass_panel.anchor_left = 1.0
	compass_panel.anchor_right = 1.0
	compass_panel.offset_left = -152
	compass_panel.offset_right = -24
	compass_panel.offset_top = 22
	compass_panel.offset_bottom = 160
	compass_panel.add_theme_stylebox_override("panel", bg_style)
	hud_layer.add_child(compass_panel)

	var c_vbox := VBoxContainer.new()
	c_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	c_vbox.add_theme_constant_override("separation", 4)
	compass_panel.add_child(c_vbox)

	c_vbox.add_child(_make_label("世界重力方向", 13, Color(0.80, 0.86, 0.94)))
	var dial := Control.new()
	dial.custom_minimum_size = Vector2(72, 72)
	dial.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c_vbox.add_child(dial)

	var dial_bg := ColorRect.new()
	dial_bg.color = Color(0.12, 0.18, 0.28, 0.92)
	dial_bg.size = Vector2(68, 68)
	dial_bg.position = Vector2(2, 2)
	dial.add_child(dial_bg)

	_compass_needle = ColorRect.new()
	_compass_needle.color = Color(1.0, 0.82, 0.28, 1.0)
	_compass_needle.size = Vector2(28, 5)
	_compass_needle.pivot_offset = Vector2(0, 2.5)
	_compass_needle.position = Vector2(36, 33.5)
	dial.add_child(_compass_needle)

	_compass_label = _make_label("0°", 12, Color(0.95, 0.85, 0.48))
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_vbox.add_child(_compass_label)

	# 左下角操作提示条（H 键可折叠）
	_help_panel = PanelContainer.new()
	_help_panel.name = "HelpPanel"
	_help_panel.anchor_top = 1.0
	_help_panel.anchor_bottom = 1.0
	_help_panel.offset_left = 24
	_help_panel.offset_right = 1040
	_help_panel.offset_top = -88
	_help_panel.offset_bottom = -22
	_help_panel.add_theme_stylebox_override("panel", bg_style)
	hud_layer.add_child(_help_panel)

	var h_vbox := VBoxContainer.new()
	h_vbox.add_theme_constant_override("separation", 4)
	_help_panel.add_child(h_vbox)
	h_vbox.add_child(_make_label("A/Space 跳/开伞/水母 ｜ B/F 黑铁球 ｜ X/J 红围巾 ｜ Y/K 磁吸 ｜ LT/U 敲钟(免费) ｜ LB/L 缩钟/弹反/哑钟 ｜ RB/Shift 冲刺/喷气 ｜ LB+RB 缩钟弹反冲刺 ｜ B+RB 铁球喷气", 13, Color(0.90, 0.94, 0.98)))
	h_vbox.add_child(_make_label("测试热键：T 切换完好/断裂质心偏移 ｜ C 切换画面转正速度 ｜ G 传送测试点(外环/中环/核心/残块) ｜ R 回起点 ｜ H 折叠说明", 14, Color(0.98, 0.84, 0.46)))


func _update_compass_widget() -> void:
	if _compass_needle == null or _compass_label == null:
		return
	if player.is_in_zero_g:
		_compass_needle.visible = false
		_compass_label.text = "0.0g 自由"
	else:
		_compass_needle.visible = true
		var gd: Vector3 = player.current_gravity_dir
		# UI 坐标 Y 轴向下，所以翻转 y 以匹配屏幕直观世界角
		_compass_needle.rotation = atan2(-gd.y, gd.x)
		var deg: int = int(roundf(rad_to_deg(camera.rotation.z)))
		_compass_label.text = "镜转 %d°" % deg


func _refresh_hud() -> void:
	if _lbl_gravity == null:
		return
	var g_col: Color = RadialGravityField.get_band_color(
		player.current_gravity_ratio,
		player.is_in_zero_g,
		gravity_field.is_in_detached_zone(player.global_position)
	)
	_lbl_gravity.text = "当前重力：%.2fg ｜ %s" % [player.current_gravity_ratio, player.current_band_name]
	_lbl_gravity.add_theme_color_override("font_color", g_col)

	if gravity_field.fractured:
		_lbl_ship_mode.text = "船体状态：断裂！（质心 -6.5, 2.0 · 右舷残块 0.0g）"
		_lbl_ship_mode.add_theme_color_override("font_color", Color(1.0, 0.72, 0.30))
	else:
		_lbl_ship_mode.text = "船体状态：完好（质心 0.0, 0.0 · 对称离心重力）"
		_lbl_ship_mode.add_theme_color_override("font_color", Color(0.56, 0.90, 0.94))

	_lbl_cam_speed.text = "画面转正：%s [C 切换]" % CAM_ROT_NAMES[_cam_speed_idx]

	_energy_bar.max_value = maxf(1.0, player.max_normal_energy)
	_energy_bar.value = player.normal_energy
	_energy_value.text = "%d" % int(roundf(player.normal_energy))

	if player.energy_exhausted:
		_energy_border.add_theme_stylebox_override("panel", _style_energy_exhausted)
		_energy_badge.text = "力竭：需完全静止回满 100%（0g 悬停静止亦可回能）"
		_energy_badge.add_theme_color_override("font_color", Color(0.96, 0.42, 0.34))
		_energy_badge.visible = true
	elif player.is_regenerating:
		_energy_border.add_theme_stylebox_override("panel", _style_energy_regen)
		_energy_badge.text = "回能：静止自动恢复中（20%/s）"
		_energy_badge.add_theme_color_override("font_color", Color(0.45, 0.94, 0.96))
		_energy_badge.visible = true
	else:
		_energy_border.add_theme_stylebox_override("panel", _style_energy_normal)
		_energy_badge.visible = false

	_lbl_state.text = "状态：" + player.get_state_label_text()


func _show_toast(msg: String, color: Color) -> void:
	if _lbl_toast == null:
		return
	_lbl_toast.text = msg
	_lbl_toast.add_theme_color_override("font_color", color)
	_toast_timer = 3.2


func _make_label(txt: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_override("font", _sys_font)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_mat(albedo: Color, rough: float, emission_col: Color, emission_energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = rough
	mat.emission_enabled = true
	mat.emission = emission_col
	mat.emission_energy_multiplier = emission_energy
	return mat
