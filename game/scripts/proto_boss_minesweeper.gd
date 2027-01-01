extends Node3D

## F10 · 04「声呐铁鹭 Boss」（潜压测漏鹭 · D-75 去皮重写总控）
## 场地：32.0m × 15.0m 湿润蓝绿舱底剖面厅（凉青钢舱壁 + 透视双 10.5m 铜质蒸汽主管）
##
## 核心机制闭环（彻底移除扫雷 10×6 网格、1~8 数字、BFS 展开与红旗！）：
## - 2 条地下发光铜质蒸汽主管（西/东各 10.5m），透过地板剖面直接可见
## - 10 枚甲板鼓包：真鼓包（白汽黄铜，Y 声呐透亮金核连向地下暗管并预热 4.0s）vs 哑灰假鼓包（踩上噗嗤喷灰煤烟轻微打滑，0 扣血！）
## - 左/右壁 2 块 ORANGE_BOUNCE 橙色弹性墙垫（把失衡打滑铁鹭直接弹回横扫暗管！）
## - 中层 y=5.0m 钢栅廊道 + 连续垂直钢柱直通地板剖面 → P2 1.0g 真空态（开伞零升力）中按 Y 声呐经钢骨传导照穿上下！
## - 4 大反击：
##   1. X/J 走砍 2 HP + pogo
##   2. B 压封实包挤出青白浮游压力核（0.6s 红闪期额外 +1 爆槽），0.4s 宽容 LB 吞入 D-60（5 HP + 0.85s 眩晕，或隔空点爆远处预热管）
##   3. Y 声呐（0 耗蓝，预热 4.0s + 2.5s 冷却）+ LT 一键微爆全场全部预热暗管（1 爆槽）
##   4. ★ B+LB 重钟震滑铁鹭撞橙墙横扫预热 10.5m 暗管链爆（首爆 8 HP + 连锁 5 HP/颗，单波封顶 18 HP！）

const CAM_BASE_POS := Vector3(0.0, 6.2, 26.8)
const CAM_FOV: float = 44.0

const PIPE_SPAN: float = 10.5
const WEST_PIPE_CENTER_X: float = -7.25 # [-12.5, -2.0]
const EAST_PIPE_CENTER_X: float = 7.25  # [2.0, 12.5]
const PIPE_Y: float = -1.18

const PREHEAT_DURATION: float = 4.0
const REARM_COOLDOWN: float = 2.5
const RED_WARN_DURATION: float = 0.60
const SOOT_COOLDOWN: float = 2.0
const SEAL_REACH: float = 2.85
const CORE_SWALLOW_REACH: float = 3.85
const CORE_LB_LENIENT_WINDOW: float = 0.40
const CORE_DRIFT_SPEED: float = 5.0
const CORE_LIFETIME: float = 4.8

const PIPE_CHAIN_FIRST_DMG: int = 8
const PIPE_CHAIN_EXTRA_DMG: int = 5
const PIPE_CHAIN_MAX_CAP: int = 18
const LT_PIPE_MINIBLAST_SINGLE: int = 6
const LT_PIPE_MINIBLAST_DUAL: int = 11

const LUMP_POSITIONS: Array[Dictionary] = [
	{"x": -11.4, "pipe_id": 0, "init_real": true},
	{"x": -8.8, "pipe_id": 0, "init_real": true},
	{"x": -6.2, "pipe_id": 0, "init_real": false},
	{"x": -3.6, "pipe_id": 0, "init_real": true},
	{"x": -1.1, "pipe_id": -1, "init_real": false},
	{"x": 1.1, "pipe_id": -1, "init_real": false},
	{"x": 3.6, "pipe_id": 1, "init_real": true},
	{"x": 6.2, "pipe_id": 1, "init_real": false},
	{"x": 8.8, "pipe_id": 1, "init_real": true},
	{"x": 11.4, "pipe_id": 1, "init_real": true},
]

enum LumpState { IDLE, RED_WARN, COOLDOWN }

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossMinesweeper = $BossMinesweeper
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var bilge_root: Node3D = $BilgeCutawayRoot
@onready var orange_pad_left: WallSurface = $Geometry/OrangeBounceLeft
@onready var orange_pad_right: WallSurface = $Geometry/OrangeBounceRight
@onready var escape_door_trigger: Area3D = $Triggers/EscapeDoorTrigger
@onready var sun_light: DirectionalLight3D = $SunLight

# HUD 节点
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_label: Label = $HUD/TopLeft/Panel/VBox/OverchargeLabel
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var pipe_meta_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/PipeMetaLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 机关核心数据
var lumps: Array[Dictionary] = []
var pipes: Array[Dictionary] = [] # [0] West 10.5m, [1] East 10.5m
var floating_cores: Array[Dictionary] = []
var vacuum_active: bool = false
var last_sonar_lit_count: int = 0
var last_pipe_chain_damage: int = 0
var last_dummy_soot_count: int = 0
var last_heron_self_blast: bool = false

# 钢柱骨传导材质缓存
var _structure_mats: Array[StandardMaterial3D] = []
var _structure_pulse_timer: float = 0.0
var _skid_hit_pipes: Dictionary = {}
var _core_lb_buffer_timer: float = 0.0
var _suppress_lt_empty_toast_timer: float = 0.0
var _base_glide_max_fall: float = 3.6
var _base_glide_drain: float = 22.0
var _iron_was_down: bool = false
var _tuck_was_down: bool = false
var _ult_was_down: bool = false
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.15
var _hitstop_active: bool = false
var _hp_pips: Array[ColorRect] = []
var _popup_font: SystemFont = null
var _quit_confirm_timer: float = 0.0
var _env_p1_bg := Color(0.11, 0.24, 0.27)
var _env_p2_bg := Color(0.05, 0.13, 0.18)
var _env_p1_amb := Color(0.58, 0.78, 0.80)
var _env_p2_amb := Color(0.24, 0.46, 0.56)


func _ready() -> void:
	_apply_cjk_system_font()
	_build_hp_pips()

	if camera != null:
		camera.position = CAM_BASE_POS
		camera.fov = CAM_FOV
		camera.current = true

	if player != null:
		player.audio_chime = audio_chime
		player.respawn_position = Vector3(-9.5, 0.85, 0.0)
		_base_glide_max_fall = player.glide_max_fall
		_base_glide_drain = player.glide_drain
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_show_toast)
		player.chime_started.connect(on_player_chime_y)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if boss != null:
		boss.audio_chime = audio_chime
		boss.set_player_ref(player)
		boss.set_arena_controller(self)
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.vacuum_alarm_triggered.connect(_on_vacuum_alarm)
		boss.defeated_signal.connect(_on_boss_defeated)
		boss.boss_feedback.connect(_show_toast)
		boss.camera_shake_requested.connect(_on_camera_shake)
		boss.hitstop_requested.connect(_on_hitstop)

	if escape_door_trigger != null:
		escape_door_trigger.body_entered.connect(func(b: Node3D) -> void:
			if b.is_in_group(&"player"):
				_show_toast("高位退门 · 按 T 脱战返回（保留通关记录）", Color(0.56, 0.96, 1.0))
		)

	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)

	_cache_structure_materials()
	_build_bilge_cutaway_visuals()
	reset_arena_state()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("04 · 声呐铁鹭 Boss：Y 声呐辨真预热 4s · B 压实包抽核 · B+LB 撞橙墙扫管链爆！", Color(0.98, 0.88, 0.42))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_restore_player_atmosphere()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.physical_keycode == KEY_R:
		full_retry_reset()
		get_viewport().set_input_as_handled()
	elif ke.physical_keycode == KEY_T:
		escape_reset()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if _suppress_lt_empty_toast_timer > 0.0:
		_suppress_lt_empty_toast_timer = maxf(0.0, _suppress_lt_empty_toast_timer - delta)

	if player != null and is_instance_valid(player):
		# P2 1.0g 真空：强制开伞零升力（不修改 eevo_player.gd）
		if vacuum_active and player.in_vacuum and player.current_state == EevoPlayer.MoveState.GLIDE:
			player.velocity.y = maxf(player.velocity.y - player.gravity_strength * 0.65 * delta, -26.0)

		if not player.has_swallowed_projectile:
			_handle_player_arena_inputs(delta)
			_tick_lumps_and_pipes(delta)
			_tick_floating_cores(delta)
			_check_player_step_on_lumps()
			_check_boss_skid_pipe_hits()
			_check_reflected_projectile_pipe_hits()


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_atmosphere(delta)
	if boss != null and boss_state_label != null:
		boss_state_label.text = boss.get_state_label()

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer == 0.0 and toast_label != null:
			toast_label.text = ""

	if _quit_confirm_timer > 0.0:
		_quit_confirm_timer = maxf(0.0, _quit_confirm_timer - delta)

	if Input.is_action_just_pressed(&"pause"):
		if _quit_confirm_timer > 0.0:
			Engine.time_scale = 1.0
			get_tree().quit()
			return
		_quit_confirm_timer = 1.5
		_show_toast("1.5 秒内再按一次 Esc / Start 退出", Color(1.0, 0.82, 0.36))


## 检测玩家 B 压封鼓包 / 0.4s 宽容 LB 吞浮游压力核 / LT 一键微爆全场预热暗管
func _handle_player_arena_inputs(delta: float) -> void:
	_core_lb_buffer_timer = maxf(0.0, _core_lb_buffer_timer - delta)

	var iron_down: bool = Input.is_action_pressed(&"iron_ball")
	var iron_just: bool = iron_down and not _iron_was_down
	_iron_was_down = iron_down

	var tuck_down: bool = Input.is_action_pressed(&"bell_tuck")
	var tuck_just: bool = tuck_down and not _tuck_was_down
	_tuck_was_down = tuck_down

	var ult_down: bool = Input.is_action_pressed(&"ultimate")
	var ult_just: bool = ult_down and not _ult_was_down
	_ult_was_down = ult_down

	# 1. LT 升级：若有预热暗管且玩家 >= 1 格爆槽，抢先拦截为全场预热暗管微爆！
	if ult_just and player.overcharge_energy >= EevoPlayer.ULTIMATE_COST - 0.001 and not get_preheated_pipe_ids().is_empty():
		trigger_lt_detonate_preheated()

	# 2. LB 0.4s 宽容窗口吞浮游青白压力核
	if tuck_just:
		_core_lb_buffer_timer = CORE_LB_LENIENT_WINDOW
		try_swallow_floating_core(player.global_position)
	elif _core_lb_buffer_timer > 0.0:
		try_swallow_floating_core(player.global_position)

	# 3. 单独按 B（避免抢 B+LB 重钟组合键！）→ 压封身旁真鼓包挤出浮游压力核
	if iron_just and not tuck_down:
		try_seal_nearest_lump(player.global_position)


## ------------------------------------------------------------
## 场景几何构建：双 10.5m 铜质蒸汽主管（地板剖面直视）+ 10 枚甲板鼓包
## ------------------------------------------------------------

func _cache_structure_materials() -> void:
	_structure_mats.clear()
	var geo := get_node_or_null("Geometry")
	if geo == null:
		return
	for node in geo.find_children("*", "MeshInstance3D", true, false):
		var p: Node = node.get_parent()
		if p != null and (p.name.begins_with("Pillar_") or p.name == "CatwalkCenter" or (p.get_parent() != null and (p.get_parent().name.begins_with("Pillar_") or p.get_parent().name == "CatwalkCenter"))):
			var mi := node as MeshInstance3D
			var mat := mi.get_surface_override_material(0) as StandardMaterial3D
			if mat != null:
				var dup := mat.duplicate() as StandardMaterial3D
				mi.set_surface_override_material(0, dup)
				_structure_mats.append(dup)


func _build_bilge_cutaway_visuals() -> void:
	if bilge_root == null:
		return
	for c in bilge_root.get_children():
		c.queue_free()
	lumps.clear()
	pipes.clear()

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.84, 0.64, 0.28)
	brass_mat.metallic = 0.78
	brass_mat.roughness = 0.28

	var flange_mat := StandardMaterial3D.new()
	flange_mat.albedo_color = Color(0.46, 0.34, 0.20)
	flange_mat.metallic = 0.72
	flange_mat.roughness = 0.38

	# 1. 地板剖面暗青舱底空腔背景板
	var cavity_mesh := MeshInstance3D.new()
	var cav_box := BoxMesh.new()
	cav_box.size = Vector3(31.6, 2.2, 0.4)
	cavity_mesh.mesh = cav_box
	cavity_mesh.position = Vector3(0.0, -1.15, -0.55)
	var cav_mat := StandardMaterial3D.new()
	cav_mat.albedo_color = Color(0.05, 0.14, 0.17)
	cav_mat.roughness = 0.90
	cavity_mesh.set_surface_override_material(0, cav_mat)
	bilge_root.add_child(cavity_mesh)

	# 2. 双 10.5m 发光铜质蒸汽主管（西/东）
	var pipe_specs: Array[Dictionary] = [
		{"id": 0, "cx": WEST_PIPE_CENTER_X, "name": "WestSteamMain"},
		{"id": 1, "cx": EAST_PIPE_CENTER_X, "name": "EastSteamMain"},
	]
	for spec in pipe_specs:
		var pid: int = int(spec["id"])
		var cx: float = float(spec["cx"])

		var main_node := Node3D.new()
		main_node.name = String(spec["name"])
		main_node.position = Vector3(cx, PIPE_Y, -0.10)
		bilge_root.add_child(main_node)

		var pipe_mat := StandardMaterial3D.new()
		pipe_mat.albedo_color = Color(0.76, 0.42, 0.18)
		pipe_mat.metallic = 0.78
		pipe_mat.roughness = 0.30
		pipe_mat.emission_enabled = true
		pipe_mat.emission = Color(0.95, 0.56, 0.18)
		pipe_mat.emission_energy_multiplier = 0.55

		var tube := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.42
		cyl.bottom_radius = 0.42
		cyl.height = PIPE_SPAN
		tube.mesh = cyl
		tube.rotation.z = deg_to_rad(90.0)
		tube.set_surface_override_material(0, pipe_mat)
		main_node.add_child(tube)

		# 管道接缝黄铜法兰环
		for fx in [-5.1, -2.5, 0.0, 2.5, 5.1]:
			var flange := MeshInstance3D.new()
			var f_cyl := CylinderMesh.new()
			f_cyl.top_radius = 0.54
			f_cyl.bottom_radius = 0.54
			f_cyl.height = 0.22
			flange.mesh = f_cyl
			flange.rotation.z = deg_to_rad(90.0)
			flange.position = Vector3(fx, 0.0, 0.0)
			flange.set_surface_override_material(0, flange_mat)
			main_node.add_child(flange)

		# 管道压力标识牌
		var p_lbl := Label3D.new()
		p_lbl.text = ("西主管 10.5m" if pid == 0 else "东主管 10.5m")
		p_lbl.font_size = 28
		p_lbl.pixel_size = 0.011
		p_lbl.outline_size = 6
		p_lbl.outline_modulate = Color(0.03, 0.06, 0.08, 0.95)
		p_lbl.modulate = Color(0.98, 0.80, 0.44)
		p_lbl.position = Vector3(0.0, -0.78, 0.42)
		if _popup_font != null:
			p_lbl.font = _popup_font
		main_node.add_child(p_lbl)

		pipes.append({
			"id": pid,
			"center_x": cx,
			"min_x": cx - PIPE_SPAN * 0.5,
			"max_x": cx + PIPE_SPAN * 0.5,
			"span": PIPE_SPAN,
			"mat": pipe_mat,
			"node": main_node,
			"flash_timer": 0.0,
		})

	# 3. 10 枚甲板鼓包（真鼓包白汽黄铜 + 哑灰假鼓包）
	var lump_cyl := CylinderMesh.new()
	lump_cyl.top_radius = 0.54
	lump_cyl.bottom_radius = 0.72
	lump_cyl.height = 0.34

	var core_sph := SphereMesh.new()
	core_sph.radius = 0.28
	core_sph.height = 0.56

	var conduit_box := BoxMesh.new()
	conduit_box.size = Vector3(0.18, 1.25, 0.14)

	var ring_torus := TorusMesh.new()
	ring_torus.inner_radius = 0.62
	ring_torus.outer_radius = 0.78

	var steam_mesh := SphereMesh.new()
	steam_mesh.radius = 0.16
	steam_mesh.height = 0.32

	for i in range(LUMP_POSITIONS.size()):
		var spec: Dictionary = LUMP_POSITIONS[i]
		var lx: float = float(spec["x"])
		var pid: int = int(spec["pipe_id"])
		var init_real: bool = bool(spec["init_real"])

		var root_node := Node3D.new()
		root_node.name = "PressureLump_%d" % i
		root_node.position = Vector3(lx, 0.16, 0.0)
		bilge_root.add_child(root_node)

		var cap_mat := StandardMaterial3D.new()
		cap_mat.albedo_color = Color(0.56, 0.58, 0.56)
		cap_mat.metallic = 0.42
		cap_mat.roughness = 0.58

		var cap_mesh := MeshInstance3D.new()
		cap_mesh.mesh = lump_cyl
		cap_mesh.set_surface_override_material(0, cap_mat)
		root_node.add_child(cap_mesh)

		var core_mat := StandardMaterial3D.new()
		core_mat.albedo_color = Color(1.0, 0.86, 0.28)
		core_mat.emission_enabled = true
		core_mat.emission = Color(1.0, 0.80, 0.20)
		core_mat.emission_energy_multiplier = 3.0

		var core_mesh := MeshInstance3D.new()
		core_mesh.mesh = core_sph
		core_mesh.position = Vector3(0.0, 0.24, 0.0)
		core_mesh.set_surface_override_material(0, core_mat)
		core_mesh.visible = false
		root_node.add_child(core_mesh)

		# 连接地下 10.5m 铜质蒸汽主管的发光导脉（Y 声呐辨真时透亮直指主管！）
		var conduit_mat := StandardMaterial3D.new()
		conduit_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		conduit_mat.albedo_color = Color(1.0, 0.82, 0.26, 0.25)
		conduit_mat.emission_enabled = true
		conduit_mat.emission = Color(1.0, 0.72, 0.18)
		conduit_mat.emission_energy_multiplier = 1.6

		var conduit_mesh := MeshInstance3D.new()
		conduit_mesh.mesh = conduit_box
		conduit_mesh.position = Vector3(0.0, -0.78, -0.02)
		conduit_mesh.set_surface_override_material(0, conduit_mat)
		conduit_mesh.visible = (pid >= 0)
		root_node.add_child(conduit_mesh)

		# 预警红环 / 预热金环
		var warn_mat := StandardMaterial3D.new()
		warn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		warn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		warn_mat.albedo_color = Color(1.0, 0.22, 0.14, 0.88)

		var warn_ring := MeshInstance3D.new()
		warn_ring.mesh = ring_torus
		warn_ring.rotation.x = deg_to_rad(90.0)
		warn_ring.position = Vector3(0.0, 0.12, 0.0)
		warn_ring.set_surface_override_material(0, warn_mat)
		warn_ring.visible = false
		root_node.add_child(warn_ring)

		# 细微白汽提示点（真鼓包偶有微汽）
		var st_mat := StandardMaterial3D.new()
		st_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		st_mat.albedo_color = Color(0.92, 0.96, 0.98, 0.44)

		var steam_hint := MeshInstance3D.new()
		steam_hint.mesh = steam_mesh
		steam_hint.position = Vector3(0.0, 0.42, 0.0)
		steam_hint.set_surface_override_material(0, st_mat)
		steam_hint.visible = init_real
		root_node.add_child(steam_hint)

		# 哑灰假鼓包被声呐照亮时的灰叉标记（绝非 1~8 数字！）
		var dummy_lbl := Label3D.new()
		dummy_lbl.text = "哑"
		dummy_lbl.font_size = 34
		dummy_lbl.pixel_size = 0.011
		dummy_lbl.modulate = Color(0.62, 0.66, 0.68, 0.92)
		dummy_lbl.outline_size = 6
		dummy_lbl.outline_modulate = Color(0.06, 0.08, 0.10, 0.95)
		dummy_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		dummy_lbl.position = Vector3(0.0, 0.88, 0.35)
		if _popup_font != null:
			dummy_lbl.font = _popup_font
		dummy_lbl.visible = false
		root_node.add_child(dummy_lbl)

		lumps.append({
			"id": i,
			"x": lx,
			"pipe_id": pid,
			"is_real": init_real,
			"init_real": init_real,
			"state": LumpState.IDLE,
			"preheat_timer": 0.0,
			"rearm_cd": 0.0,
			"reveal_timer": 0.0,
			"warn_timer": 0.0,
			"soot_cd": 0.0,
			"root": root_node,
			"cap_mesh": cap_mesh,
			"cap_mat": cap_mat,
			"core_mesh": core_mesh,
			"core_mat": core_mat,
			"conduit_mesh": conduit_mesh,
			"conduit_mat": conduit_mat,
			"warn_ring": warn_ring,
			"warn_mat": warn_mat,
			"steam_hint": steam_hint,
			"dummy_mark": dummy_lbl,
		})


func reset_arena_state() -> void:
	for core in floating_cores:
		var n := core.get("node") as Node3D
		if n != null and is_instance_valid(n):
			n.queue_free()
	floating_cores.clear()
	_skid_hit_pipes.clear()
	last_sonar_lit_count = 0
	last_pipe_chain_damage = 0
	last_dummy_soot_count = 0
	last_heron_self_blast = false
	_core_lb_buffer_timer = 0.0
	_structure_pulse_timer = 0.0

	for i in range(lumps.size()):
		var l: Dictionary = lumps[i]
		l["is_real"] = bool(l["init_real"])
		l["state"] = LumpState.IDLE
		l["preheat_timer"] = 0.0
		l["rearm_cd"] = 0.0
		l["reveal_timer"] = 0.0
		l["warn_timer"] = 0.0
		l["soot_cd"] = 0.0
		lumps[i] = l
		_sync_lump_visual(i)

	for i in range(pipes.size()):
		pipes[i]["flash_timer"] = 0.0


## ------------------------------------------------------------
## 鼓包与地下蒸汽主管核心逻辑
## ------------------------------------------------------------

func get_lump_data(lump_id: int) -> Dictionary:
	if lump_id < 0 or lump_id >= lumps.size():
		return {}
	return lumps[lump_id]


func get_active_real_lump_count() -> int:
	var c: int = 0
	for l in lumps:
		if bool(l["is_real"]):
			c += 1
	return c


func get_preheated_lump_ids() -> Array[int]:
	var ids: Array[int] = []
	for l in lumps:
		if bool(l["is_real"]) and float(l["preheat_timer"]) > 0.0:
			ids.append(int(l["id"]))
	return ids


func get_preheated_pipe_ids() -> Array[int]:
	var seen: Dictionary = {}
	var res: Array[int] = []
	for l in lumps:
		if bool(l["is_real"]) and float(l["preheat_timer"]) > 0.0 and int(l["pipe_id"]) >= 0:
			var pid: int = int(l["pipe_id"])
			if not seen.has(pid):
				seen[pid] = true
				res.append(pid)
	return res


## Y 声呐（0 耗蓝）：辨真 + 预热就绪真鼓包 4.0s（ expires 后 2.5s 冷却）
## P2 1.0g 真空下经 y=5.0m 钢栅廊道 + 垂直钢柱骨传导，无论站在廊道还是甲板均透穿两根暗管！
func on_player_chime_y() -> void:
	if player == null or not is_instance_valid(player):
		return
	emit_sonar_wave(player.global_position)


func emit_sonar_wave(center_world: Vector3) -> int:
	_spawn_sonar_ring_vfx(center_world)
	_structure_pulse_timer = 1.45 if vacuum_active else 0.70

	var preheated_count: int = 0
	var cooling_count: int = 0
	for i in range(lumps.size()):
		var l: Dictionary = lumps[i]
		l["reveal_timer"] = PREHEAT_DURATION
		if bool(l["is_real"]):
			if float(l["preheat_timer"]) > 0.0:
				preheated_count += 1
			elif float(l["rearm_cd"]) <= 0.0:
				l["preheat_timer"] = PREHEAT_DURATION
				preheated_count += 1
			else:
				cooling_count += 1
		lumps[i] = l
		_sync_lump_visual(i)

	last_sonar_lit_count = preheated_count
	if vacuum_active:
		if preheated_count > 0:
			_show_toast("钢柱骨传导声呐！透亮并预热 %d 枚真鼓包（4.0s）· 可 LT 微爆或 B+LB 撞墙链爆！" % preheated_count, Color(0.42, 0.96, 1.0))
		elif cooling_count > 0:
			_show_toast("真鼓包回压冷却中（2.5s）· 稍后再敲 Y", Color(0.76, 0.90, 0.96))
	else:
		if preheated_count > 0:
			_show_toast("Y 声呐识真！金核实包预热 %d 枚（4.0s）· 哑灰假包喷烟无伤" % preheated_count, Color(0.46, 0.96, 0.92))
	_refresh_boss_hud()
	return preheated_count


## 玩家踩踏鼓包：假鼓包喷无害灰煤烟 + 轻微打滑（0 扣血！）；真鼓包进入 0.6s 红闪提醒按 B 压封！
func _check_player_step_on_lumps() -> void:
	if player == null or not is_instance_valid(player) or player.current_state == EevoPlayer.MoveState.RESPAWN:
		return
	var px: float = player.global_position.x
	var py: float = player.global_position.y
	if py > 0.92:
		return

	for i in range(lumps.size()):
		var l: Dictionary = lumps[i]
		if absf(px - float(l["x"])) > 0.72:
			continue
		if not bool(l["is_real"]):
			if float(l["soot_cd"]) <= 0.0:
				trigger_dummy_soot_puff(i, true)
		else:
			if int(l["state"]) == LumpState.IDLE and float(l["rearm_cd"]) <= 0.0:
				trigger_real_red_warn(i)


## 哑灰假鼓包：喷无害灰煤烟 + 搞笑轻滑（严格 0 HP 损伤！）
func trigger_dummy_soot_puff(lump_id: int, affect_player: bool = true) -> void:
	if lump_id < 0 or lump_id >= lumps.size():
		return
	var l: Dictionary = lumps[lump_id]
	l["soot_cd"] = SOOT_COOLDOWN
	lumps[lump_id] = l
	last_dummy_soot_count += 1
	var pos := Vector3(float(l["x"]), 0.35, 0.2)
	_spawn_soot_cloud_vfx(pos)
	if affect_player and player != null and is_instance_valid(player):
		var slip_dir: float = player.facing if absf(player.facing) > 0.1 else 1.0
		player.velocity.x = slip_dir * 7.2
		player.velocity.y = maxf(player.velocity.y, 4.2)
		_spawn_popup("噗嗤! 哑灰假包 (0伤)", pos, Color(0.76, 0.80, 0.82))
		_show_toast("踩到哑灰假包！喷烟打滑不扣血——快敲 Y 声呐辨真！", Color(0.78, 0.84, 0.86))
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()


## 真鼓包进入 0.6s 红闪警告：期间按 B 压封额外 +1 爆槽！
func trigger_real_red_warn(lump_id: int) -> bool:
	if lump_id < 0 or lump_id >= lumps.size():
		return false
	var l: Dictionary = lumps[lump_id]
	if not bool(l["is_real"]) or int(l["state"]) != LumpState.IDLE:
		return false
	l["state"] = LumpState.RED_WARN
	l["warn_timer"] = RED_WARN_DURATION
	lumps[lump_id] = l
	_sync_lump_visual(lump_id)
	_spawn_popup("红闪! 快按 B 封压(+1爆槽)", Vector3(float(l["x"]), 0.65, 0.3), Color(1.0, 0.42, 0.22))
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()
	return true


## B 压封身旁真鼓包 → 弹出青白浮游压力核缓缓飘向玩家（0.6s 红闪期内额外 +1 爆槽！）
func try_seal_nearest_lump(world_pos: Vector3) -> Dictionary:
	var best_id: int = -1
	var best_d: float = SEAL_REACH
	for i in range(lumps.size()):
		var l: Dictionary = lumps[i]
		if not bool(l["is_real"]):
			continue
		if int(l["state"]) == LumpState.COOLDOWN:
			continue
		var dx: float = absf(float(l["x"]) - world_pos.x)
		var dy: float = absf(0.2 - world_pos.y)
		if dy > 2.2:
			continue
		if dx <= best_d:
			best_d = dx
			best_id = i
	if best_id < 0:
		return {}
	return seal_real_lump(best_id)


func seal_real_lump(lump_id: int) -> Dictionary:
	if lump_id < 0 or lump_id >= lumps.size():
		return {}
	var l: Dictionary = lumps[lump_id]
	if not bool(l["is_real"]):
		return {}
	var was_red_warn: bool = (int(l["state"]) == LumpState.RED_WARN)
	l["state"] = LumpState.COOLDOWN
	l["warn_timer"] = 0.0
	l["preheat_timer"] = 0.0
	l["rearm_cd"] = REARM_COOLDOWN
	l["is_real"] = false # 已压泄，交由 Boss 后续补埋（若 <2）
	lumps[lump_id] = l
	_sync_lump_visual(lump_id)

	var granted_oc: bool = false
	if was_red_warn and player != null and is_instance_valid(player):
		player.gain_overcharge(1)
		granted_oc = true

	var spawn_pos := Vector3(float(l["x"]), 1.15, 0.0)
	var core := _spawn_floating_pressure_core(spawn_pos)
	if audio_chime != null:
		audio_chime.play_orb_pickup()
	if granted_oc:
		_spawn_popup("抢封 +1 爆槽!", spawn_pos, Color(1.0, 0.88, 0.28))
		_show_toast("0.6s 红闪抢封 +1 爆槽！按 LB 宽容吞入压力核进 D-60（5 HP / 遥控点爆暗管）！", Color(0.46, 0.98, 1.0))
	else:
		_spawn_popup("挤出压力核! 按 LB 吞", spawn_pos, Color(0.48, 0.96, 1.0))
		_show_toast("挤出青白压力核！0.4s 宽容窗按 LB 吞入 D-60（5 HP + 0.85s 眩晕）！", Color(0.48, 0.96, 1.0))
	_refresh_boss_hud()
	return {"lump_id": lump_id, "granted_overcharge": granted_oc, "core": core}


func _spawn_floating_pressure_core(spawn_pos: Vector3) -> Dictionary:
	var node := Node3D.new()
	node.name = "FloatingPressureCore"
	node.position = spawn_pos

	var orb := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.34
	sph.height = 0.68
	orb.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.76, 0.98, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.40, 0.96, 1.0)
	mat.emission_energy_multiplier = 3.2
	orb.set_surface_override_material(0, mat)
	node.add_child(orb)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.44
	tm.outer_radius = 0.56
	ring.mesh = tm
	ring.rotation.x = deg_to_rad(90.0)
	var rmat := StandardMaterial3D.new()
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.86, 0.98, 1.0, 0.86)
	ring.set_surface_override_material(0, rmat)
	node.add_child(ring)

	if bilge_root != null:
		bilge_root.add_child(node)
	else:
		add_child(node)

	var data := {"node": node, "life": CORE_LIFETIME, "bob": 0.0}
	floating_cores.append(data)
	return data


func _tick_floating_cores(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var target := Vector3(player.global_position.x, player.global_position.y + 0.35, 0.0)
	var i: int = floating_cores.size() - 1
	while i >= 0:
		var c: Dictionary = floating_cores[i]
		var n := c.get("node") as Node3D
		if n == null or not is_instance_valid(n):
			floating_cores.remove_at(i)
			i -= 1
			continue
		c["life"] = float(c["life"]) - delta
		c["bob"] = float(c["bob"]) + delta * 5.0
		var to_p: Vector3 = target - n.position
		to_p.z = 0.0
		var dist: float = to_p.length()
		if dist > 0.25:
			n.position += (to_p / dist) * minf(dist, CORE_DRIFT_SPEED * delta)
		n.position.y += sin(float(c["bob"])) * 0.015
		n.rotation.z += delta * 2.6
		if float(c["life"]) <= 0.0:
			# 错过吞核：友好消散，绝不伤人！
			n.queue_free()
			floating_cores.remove_at(i)
		else:
			floating_cores[i] = c
		i -= 1


## 0.4s 宽容 LB 窗口吞入浮游青白压力核 -> 进 D-60 真时停（5 HP + 0.85s 眩晕 / 遥控爆暗管！）
func try_swallow_floating_core(world_pos: Vector3) -> bool:
	var best_idx: int = -1
	var best_d: float = CORE_SWALLOW_REACH
	for i in range(floating_cores.size()):
		var n := floating_cores[i].get("node") as Node3D
		if n == null or not is_instance_valid(n):
			continue
		var d: float = Vector2(n.position.x - world_pos.x, n.position.y - world_pos.y).length()
		if d <= best_d:
			best_d = d
			best_idx = i
	if best_idx < 0:
		return false

	var chosen := floating_cores[best_idx].get("node") as Node3D
	var fx_pos: Vector3 = chosen.position if chosen != null else world_pos
	if chosen != null and is_instance_valid(chosen):
		chosen.queue_free()
	floating_cores.remove_at(best_idx)
	_core_lb_buffer_timer = 0.0

	if audio_chime != null:
		audio_chime.play_parry_ding()
	if player != null and is_instance_valid(player):
		player._consume_parry_success()
		player._refill_normal_energy(player.max_normal_energy)
		player.gain_overcharge(1)
		player._begin_projectile_swallow()
	_spawn_popup("吞入压力核! D-60", fx_pos, Color(0.46, 0.98, 1.0))
	_show_toast("成功吞入压力核！D-60 瞄准铁鹭轰 5 HP + 0.85s 眩晕，或隔空点爆远处预热暗管！", Color(0.46, 0.98, 1.0))
	return true


## LT 升级：耗 1 格爆槽一键微爆全场所有已预热暗管！
func trigger_lt_detonate_preheated() -> int:
	var pre_pipes: Array[int] = get_preheated_pipe_ids()
	if pre_pipes.is_empty():
		return 0
	if player != null and is_instance_valid(player):
		if player.overcharge_energy < EevoPlayer.ULTIMATE_COST - 0.001:
			return 0
		player.overcharge_energy = maxf(0.0, player.overcharge_energy - EevoPlayer.ULTIMATE_COST)
		player.stats_changed.emit()
		_suppress_lt_empty_toast_timer = 0.25

	var consumed_lumps: int = 0
	for pid in pre_pipes:
		for i in range(lumps.size()):
			var l: Dictionary = lumps[i]
			if int(l["pipe_id"]) == pid and bool(l["is_real"]) and float(l["preheat_timer"]) > 0.0:
				l["preheat_timer"] = 0.0
				l["state"] = LumpState.COOLDOWN
				l["rearm_cd"] = REARM_COOLDOWN
				l["is_real"] = false
				lumps[i] = l
				_sync_lump_visual(i)
				_spawn_steam_geyser_vfx(Vector3(float(l["x"]), 0.0, 0.2), 1.0)
				consumed_lumps += 1
		if pid >= 0 and pid < pipes.size():
			pipes[pid]["flash_timer"] = 0.55

	var dmg: int = LT_PIPE_MINIBLAST_DUAL if pre_pipes.size() >= 2 else LT_PIPE_MINIBLAST_SINGLE
	if audio_chime != null:
		audio_chime.play_ultimate_blast()
		audio_chime.play_heavy_clash_boom()
	if boss != null and is_instance_valid(boss) and not boss.is_defeated:
		var dealt: int = boss.apply_damage_with_phase_lock(dmg, &"lt_pipe_miniblast")
		boss.apply_stun(1.0, Vector3.UP)
		_spawn_popup("LT 全管微爆 -%d!" % dealt, boss.get_hit_center() + Vector3(0.0, 1.4, 0.0), Color(0.42, 0.98, 1.0))
	_on_camera_shake(0.36, 0.24)
	_show_toast("LT 全场暗管微爆！引爆 %d 条主管（%d 枚实包），造成 %d HP + 眩晕！" % [pre_pipes.size(), consumed_lumps, dmg], Color(0.42, 0.98, 1.0))
	_refresh_boss_hud()
	return dmg


## 引爆单条 10.5m 蒸汽主管的全部预热鼓包（首爆 8 HP + 连锁 5 HP/颗，单波严格封顶 18 HP！）
func trigger_pipe_chain(pipe_id: int, source: StringName = &"skid_chain", respect_skid_cap: bool = false) -> int:
	if pipe_id < 0 or pipe_id >= pipes.size():
		return 0
	var pre_ids: Array[int] = []
	for i in range(lumps.size()):
		var l: Dictionary = lumps[i]
		if int(l["pipe_id"]) == pipe_id and bool(l["is_real"]) and float(l["preheat_timer"]) > 0.0:
			pre_ids.append(i)
	if pre_ids.is_empty():
		return 0

	var chain_count: int = pre_ids.size()
	var raw_dmg: int = PIPE_CHAIN_FIRST_DMG + PIPE_CHAIN_EXTRA_DMG * maxi(0, chain_count - 1)
	var capped_dmg: int = mini(PIPE_CHAIN_MAX_CAP, raw_dmg)
	if respect_skid_cap and boss != null and is_instance_valid(boss):
		var room_left: int = maxi(0, PIPE_CHAIN_MAX_CAP - boss.get_skid_pipe_damage_dealt())
		capped_dmg = mini(capped_dmg, room_left)
		boss.add_skid_pipe_damage(capped_dmg)

	var avg_x: float = 0.0
	for k in range(pre_ids.size()):
		var lid: int = pre_ids[k]
		var l: Dictionary = lumps[lid]
		avg_x += float(l["x"])
		l["preheat_timer"] = 0.0
		l["warn_timer"] = 0.0
		l["state"] = LumpState.COOLDOWN
		l["rearm_cd"] = REARM_COOLDOWN
		l["is_real"] = false
		lumps[lid] = l
		_sync_lump_visual(lid)
		_spawn_steam_geyser_vfx(Vector3(float(l["x"]), 0.0, 0.25), 1.35 + float(k) * 0.14)
	avg_x /= float(chain_count)
	pipes[pipe_id]["flash_timer"] = 0.72
	last_pipe_chain_damage = capped_dmg

	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	if capped_dmg > 0 and boss != null and is_instance_valid(boss) and not boss.is_defeated:
		var dealt: int = boss.apply_damage_with_phase_lock(capped_dmg, source)
		var keep_skid: bool = (source == &"skid_chain" and boss.state == BossMinesweeper.BossState.SKIDDING)
		boss.on_pipe_chain_blast(chain_count, dealt, Vector3(avg_x, 0.0, 0.0), keep_skid)
		_show_toast("10.5m 暗管链爆 ×%d 枚！造成 %d HP（封顶 %d）！" % [chain_count, capped_dmg, PIPE_CHAIN_MAX_CAP], Color(1.0, 0.48, 0.18))
	_refresh_boss_hud()
	return capped_dmg


## ------------------------------------------------------------
## Boss 交互回调（补埋 / 听包啄包 / P2 跃砸 / 橙墙反弹 / 打滑扫管）
## ------------------------------------------------------------

func on_boss_skid_started() -> void:
	_skid_hit_pipes.clear()


func get_preferred_skid_dir(boss_x: float, fallback_dir: float) -> float:
	var pre_pipes: Array[int] = get_preheated_pipe_ids()
	if not pre_pipes.is_empty():
		var best_dist: float = INF
		var best_dir: float = fallback_dir
		for pid in pre_pipes:
			var cx: float = float(pipes[pid]["center_x"])
			var dx: float = cx - boss_x
			if absf(dx) > 0.6 and absf(dx) < best_dist:
				best_dist = absf(dx)
				best_dir = 1.0 if dx > 0.0 else -1.0
		return best_dir
	return fallback_dir


func trigger_orange_wall_bounce_fx(normal_x: float) -> void:
	var pad: WallSurface = orange_pad_left if normal_x > 0.0 else orange_pad_right
	if pad != null:
		pad.trigger_bounce(pad.global_position + Vector3(normal_x * 0.3, -1.0, 0.0), Vector3(normal_x, 0.0, 0.0))


## SEED_SEAM_PRESSURE：若现存真鼓包 < 2 则补充（严禁破坏或覆盖任何正在预热的真鼓包！）
func replenish_real_lumps_if_low() -> int:
	if get_active_real_lump_count() >= 2:
		return 0
	var seeded: int = 0
	for i in range(lumps.size()):
		var l: Dictionary = lumps[i]
		if int(l["pipe_id"]) < 0:
			continue
		if bool(l["is_real"]) or float(l["preheat_timer"]) > 0.0:
			continue
		if float(l["rearm_cd"]) > 0.4:
			continue
		l["is_real"] = true
		l["state"] = LumpState.IDLE
		l["rearm_cd"] = 0.0
		lumps[i] = l
		_sync_lump_visual(i)
		_spawn_popup("补埋实包", Vector3(float(l["x"]), 0.75, 0.25), Color(0.98, 0.80, 0.30))
		seeded += 1
		if get_active_real_lump_count() >= 4:
			break
	_refresh_boss_hud()
	return seeded


func pick_lump_for_heron_listen(boss_x: float) -> Dictionary:
	var best_id: int = -1
	var best_score: float = INF
	for i in range(lumps.size()):
		var l: Dictionary = lumps[i]
		var dx: float = absf(float(l["x"]) - boss_x)
		# 优先挑附近真鼓包或预热鼓包
		var prio_bonus: float = -3.0 if (bool(l["is_real"]) and float(l["preheat_timer"]) > 0.0) else (-1.2 if bool(l["is_real"]) else 0.0)
		var score: float = dx + prio_bonus
		if score < best_score:
			best_score = score
			best_id = i
	if best_id < 0:
		return {}
	return {"id": best_id, "x": float(lumps[best_id]["x"])}


## 铁鹭啄包：若啄中 Y 预热实包 → 当场自爆管链（8~18 HP）！假包喷烟咳嗽，未预热实包安全泄汽
func on_heron_peck_lump(lump_id: int) -> String:
	if lump_id < 0 or lump_id >= lumps.size():
		return "none"
	var l: Dictionary = lumps[lump_id]
	var lx: float = float(l["x"])
	if not bool(l["is_real"]):
		trigger_dummy_soot_puff(lump_id, false)
		_spawn_popup("啄到哑灰! 咳咳~", Vector3(lx, 1.35, 0.4), Color(0.76, 0.80, 0.82))
		return "dummy_cough"

	if float(l["preheat_timer"]) > 0.0 and int(l["pipe_id"]) >= 0:
		last_heron_self_blast = true
		var dmg: int = trigger_pipe_chain(int(l["pipe_id"]), &"heron_self_blast", false)
		_spawn_popup("骗啄自爆 -%d!" % dmg, Vector3(lx, 1.65, 0.5), Color(1.0, 0.52, 0.16))
		_show_toast("漂亮！铁鹭被骗啄中预热实包，自爆主管损失 %d HP！" % dmg, Color(1.0, 0.86, 0.28))
		return "self_blast"

	# 未预热实包：铁鹭安全泄汽给玩家提示
	l["rearm_cd"] = REARM_COOLDOWN
	lumps[lump_id] = l
	_sync_lump_visual(lump_id)
	_spawn_soot_cloud_vfx(Vector3(lx, 0.4, 0.2))
	_spawn_popup("未预热! 漏气了", Vector3(lx, 1.25, 0.4), Color(0.95, 0.84, 0.54))
	return "safe_vent"


func on_heron_overhead_slam(boss_x: float) -> void:
	for i in range(lumps.size()):
		var l: Dictionary = lumps[i]
		if bool(l["is_real"]) and float(l["preheat_timer"]) > 0.0 and absf(float(l["x"]) - boss_x) <= 1.85:
			trigger_pipe_chain(int(l["pipe_id"]), &"overhead_self_blast", false)
			return


func _check_boss_skid_pipe_hits() -> void:
	if boss == null or not is_instance_valid(boss) or boss.is_defeated or boss.state != BossMinesweeper.BossState.SKIDDING:
		return
	var bx: float = boss.global_position.x
	for pid in get_preheated_pipe_ids():
		if _skid_hit_pipes.has(pid):
			continue
		var p: Dictionary = pipes[pid]
		if bx >= float(p["min_x"]) - 0.8 and bx <= float(p["max_x"]) + 0.8:
			_skid_hit_pipes[pid] = true
			trigger_pipe_chain(pid, &"skid_chain", true)


func _check_reflected_projectile_pipe_hits() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		var proj := node as EnemyProjectile
		if proj == null or not is_instance_valid(proj) or not proj.is_player_reflected:
			continue
		var ppos: Vector3 = proj.global_position
		if ppos.y > 1.8:
			continue
		for i in range(lumps.size()):
			var l: Dictionary = lumps[i]
			if bool(l["is_real"]) and float(l["preheat_timer"]) > 0.0 and int(l["pipe_id"]) >= 0:
				if absf(ppos.x - float(l["x"])) <= 1.05:
					trigger_pipe_chain(int(l["pipe_id"]), &"d60_remote_pipe", false)
					proj.queue_free()
					return


func _tick_lumps_and_pipes(delta: float) -> void:
	for i in range(lumps.size()):
		var l: Dictionary = lumps[i]
		var dirty: bool = false

		if float(l["soot_cd"]) > 0.0:
			l["soot_cd"] = maxf(0.0, float(l["soot_cd"]) - delta)

		if float(l["reveal_timer"]) > 0.0:
			l["reveal_timer"] = maxf(0.0, float(l["reveal_timer"]) - delta)
			dirty = true

		if float(l["preheat_timer"]) > 0.0:
			l["preheat_timer"] = maxf(0.0, float(l["preheat_timer"]) - delta)
			if float(l["preheat_timer"]) <= 0.0 and bool(l["is_real"]):
				# 预热 4.0s 结束 -> 自动进入 2.5s 冷却
				l["rearm_cd"] = REARM_COOLDOWN
			dirty = true
		elif float(l["rearm_cd"]) > 0.0:
			l["rearm_cd"] = maxf(0.0, float(l["rearm_cd"]) - delta)
			if float(l["rearm_cd"]) <= 0.0 and int(l["state"]) == LumpState.COOLDOWN:
				l["state"] = LumpState.IDLE
			dirty = true

		if int(l["state"]) == LumpState.RED_WARN:
			l["warn_timer"] = maxf(0.0, float(l["warn_timer"]) - delta)
			dirty = true
			if float(l["warn_timer"]) <= 0.0:
				# 0.6s 红闪到期未按 B 封压 -> 小蒸汽喷口弹开（轻惩 1 HP）
				l["state"] = LumpState.COOLDOWN
				l["rearm_cd"] = REARM_COOLDOWN
				l["preheat_timer"] = 0.0
				_spawn_steam_geyser_vfx(Vector3(float(l["x"]), 0.0, 0.25), 0.75)
				if player != null and is_instance_valid(player) and absf(player.global_position.x - float(l["x"])) <= 1.25 and player.global_position.y <= 1.4:
					player.take_damage(1, Vector3(0.0, 0.9, 0.0), &"lump_pop")
				_refresh_boss_hud()

		lumps[i] = l
		if dirty:
			_sync_lump_visual(i)

	for i in range(pipes.size()):
		var p: Dictionary = pipes[i]
		if float(p["flash_timer"]) > 0.0:
			p["flash_timer"] = maxf(0.0, float(p["flash_timer"]) - delta)
		var mat := p["mat"] as StandardMaterial3D
		if mat != null:
			var has_preheat: bool = false
			for l in lumps:
				if int(l["pipe_id"]) == i and bool(l["is_real"]) and float(l["preheat_timer"]) > 0.0:
					has_preheat = true
					break
			var target_e: float = 3.8 if float(p["flash_timer"]) > 0.0 else (2.4 if has_preheat else (0.95 if vacuum_active else 0.55))
			mat.emission_energy_multiplier = lerpf(mat.emission_energy_multiplier, target_e, minf(1.0, delta * 9.0))


func _sync_lump_visual(idx: int) -> void:
	if idx < 0 or idx >= lumps.size():
		return
	var l: Dictionary = lumps[idx]
	var is_real: bool = bool(l["is_real"])
	var preheat: float = float(l["preheat_timer"])
	var revealed: bool = float(l["reveal_timer"]) > 0.0
	var st: int = int(l["state"])

	var cap_mat := l["cap_mat"] as StandardMaterial3D
	var core_mesh := l["core_mesh"] as MeshInstance3D
	var conduit_mesh := l["conduit_mesh"] as MeshInstance3D
	var conduit_mat := l["conduit_mat"] as StandardMaterial3D
	var warn_ring := l["warn_ring"] as MeshInstance3D
	var warn_mat := l["warn_mat"] as StandardMaterial3D
	var steam_hint := l["steam_hint"] as MeshInstance3D
	var dummy_mark := l["dummy_mark"] as Label3D

	if cap_mat != null:
		if st == LumpState.RED_WARN:
			cap_mat.albedo_color = Color(0.95, 0.28, 0.16)
			cap_mat.emission_enabled = true
			cap_mat.emission = Color(1.0, 0.22, 0.10)
			cap_mat.emission_energy_multiplier = 2.0
		elif is_real and preheat > 0.0:
			cap_mat.albedo_color = Color(0.96, 0.78, 0.28)
			cap_mat.emission_enabled = true
			cap_mat.emission = Color(1.0, 0.80, 0.22)
			cap_mat.emission_energy_multiplier = 1.6
		elif is_real:
			cap_mat.albedo_color = Color(0.76, 0.68, 0.44)
			cap_mat.emission_enabled = false
		else:
			cap_mat.albedo_color = Color(0.36, 0.39, 0.40)
			cap_mat.emission_enabled = false

	if core_mesh != null:
		core_mesh.visible = is_real and (preheat > 0.0 or st == LumpState.RED_WARN)

	if conduit_mesh != null and conduit_mat != null:
		var has_pipe: bool = int(l["pipe_id"]) >= 0
		conduit_mesh.visible = has_pipe and is_real
		if conduit_mesh.visible:
			var bright: bool = (preheat > 0.0)
			conduit_mat.albedo_color = Color(1.0, 0.88, 0.32, 0.90 if bright else 0.30)
			conduit_mat.emission_energy_multiplier = 3.4 if bright else 0.9

	if warn_ring != null and warn_mat != null:
		warn_ring.visible = (st == LumpState.RED_WARN or (is_real and preheat > 0.0))
		if st == LumpState.RED_WARN:
			warn_mat.albedo_color = Color(1.0, 0.22, 0.14, 0.92)
		else:
			warn_mat.albedo_color = Color(1.0, 0.88, 0.28, 0.72)

	if steam_hint != null:
		steam_hint.visible = is_real and float(l["rearm_cd"]) <= 0.0

	if dummy_mark != null:
		dummy_mark.visible = (not is_real) and revealed


## ------------------------------------------------------------
## P2 1.0g 真空态、重置、镜头与 VFX
## ------------------------------------------------------------

func _on_vacuum_alarm() -> void:
	_set_vacuum_state(true)
	if player != null and is_instance_valid(player):
		emit_sonar_wave(player.global_position)


func _set_vacuum_state(active: bool) -> void:
	vacuum_active = active
	if player != null and is_instance_valid(player):
		player.set_in_vacuum(active)
		if active:
			player.glide_max_fall = 26.0
			player.glide_drain = 0.0
		else:
			player.glide_max_fall = _base_glide_max_fall
			player.glide_drain = _base_glide_drain


func _restore_player_atmosphere() -> void:
	if player != null and is_instance_valid(player):
		player.set_in_vacuum(false)
		player.glide_max_fall = _base_glide_max_fall
		player.glide_drain = _base_glide_drain


func _on_boss_hp_changed(_hp_left: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	_set_vacuum_state(new_phase >= 2)
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	_set_vacuum_state(false)
	_refresh_boss_hud()


## D-72 / T 键脱战复位（保留 permanently_defeated！）
func escape_reset() -> void:
	Engine.time_scale = 1.0
	_set_vacuum_state(false)
	if player != null and is_instance_valid(player):
		player._clear_swallow_state()
		player.global_position = Vector3(-9.5, 0.85, 0.0)
		player.velocity = Vector3.ZERO
		player.hp = EevoPlayer.MAX_HP
		player.normal_energy = player.max_normal_energy
		player.energy_exhausted = false
		player.stats_changed.emit()
	_clear_projectiles()
	if boss != null and is_instance_valid(boss):
		boss.escape_reset()
	reset_arena_state()
	_refresh_boss_hud()
	_show_toast("已安全脱战回航（通关记录已保留！）", Color(0.56, 0.96, 1.0))


## R 键彻底重打复位（清空通关记录，回 88/88 P1 1.0g 增压）
func full_retry_reset() -> void:
	Engine.time_scale = 1.0
	_set_vacuum_state(false)
	if player != null and is_instance_valid(player):
		player._clear_swallow_state()
		player.global_position = Vector3(-9.5, 0.85, 0.0)
		player.velocity = Vector3.ZERO
		player.hp = EevoPlayer.MAX_HP
		player.normal_energy = player.max_normal_energy
		player.overcharge_energy = 0.0
		player.energy_exhausted = false
		player.current_state = EevoPlayer.MoveState.NORMAL
		player.stats_changed.emit()
	_clear_projectiles()
	if boss != null and is_instance_valid(boss):
		boss.full_retry_reset()
	reset_arena_state()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重开！声呐铁鹭 88/88 P1 增压舱就绪", Color(0.98, 0.88, 0.42))


func _clear_projectiles() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(node):
			node.queue_free()


func _update_atmosphere(delta: float) -> void:
	if _structure_pulse_timer > 0.0:
		_structure_pulse_timer = maxf(0.0, _structure_pulse_timer - delta)

	if world_env != null and world_env.environment != null:
		var t_bg: Color = _env_p2_bg if vacuum_active else _env_p1_bg
		var t_amb: Color = _env_p2_amb if vacuum_active else _env_p1_amb
		world_env.environment.background_color = world_env.environment.background_color.lerp(t_bg, minf(1.0, delta * 3.5))
		world_env.environment.ambient_light_color = world_env.environment.ambient_light_color.lerp(t_amb, minf(1.0, delta * 3.5))
		world_env.environment.ambient_light_energy = lerpf(world_env.environment.ambient_light_energy, 0.50 if vacuum_active else 0.78, minf(1.0, delta * 3.5))
	if sun_light != null:
		sun_light.light_energy = lerpf(sun_light.light_energy, 0.72 if vacuum_active else 1.32, minf(1.0, delta * 3.5))

	# 钢栅廊道与垂直立柱骨传导发光脉动
	for sm in _structure_mats:
		if _structure_pulse_timer > 0.0:
			sm.emission_enabled = true
			sm.emission = Color(0.32, 0.94, 1.0)
			sm.emission_energy_multiplier = lerpf(sm.emission_energy_multiplier, 1.75 if vacuum_active else 0.95, minf(1.0, delta * 10.0))
		else:
			sm.emission_enabled = vacuum_active
			sm.emission = Color(0.18, 0.58, 0.68)
			sm.emission_energy_multiplier = lerpf(sm.emission_energy_multiplier, 0.25 if vacuum_active else 0.0, minf(1.0, delta * 5.0))


func _update_camera(delta: float) -> void:
	if camera == null:
		return
	var offset := Vector3.ZERO
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var ratio: float = _shake_timer / maxf(0.01, _shake_duration)
		var amp: float = _shake_strength * ratio
		offset = Vector3(randf_range(-amp, amp), randf_range(-amp, amp), 0.0)
	camera.position = CAM_BASE_POS + offset


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = maxf(0.05, duration)
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or (player != null and player.has_swallowed_projectile):
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	if not is_inside_tree():
		_hitstop_active = false
		return
	if player == null or not player.has_swallowed_projectile:
		Engine.time_scale = 1.0
	_hitstop_active = false


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	flash_overlay.color.a = 0.52
	var tw := create_tween()
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.28)


func _spawn_sonar_ring_vfx(center_pos: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.02
	ring.mesh = tm
	ring.rotation.x = deg_to_rad(90.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.32, 0.96, 1.0, 0.92)
	ring.set_surface_override_material(0, mat)
	add_child(ring)
	ring.global_position = Vector3(center_pos.x, center_pos.y, 0.45)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(11.0, 11.0, 1.0), 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.65)
	tw.chain().tween_callback(ring.queue_free)


func _spawn_soot_cloud_vfx(world_pos: Vector3) -> void:
	for k in range(4):
		var puff := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.28 + 0.08 * float(k)
		sph.height = sph.radius * 2.0
		puff.mesh = sph
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.42, 0.44, 0.45, 0.72)
		puff.set_surface_override_material(0, mat)
		add_child(puff)
		puff.global_position = world_pos + Vector3(randf_range(-0.4, 0.4), 0.1, 0.25)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "global_position", puff.global_position + Vector3(randf_range(-0.9, 0.9), randf_range(0.8, 1.9), 0.0), 0.52)
		tw.tween_property(puff, "scale", Vector3.ONE * 1.9, 0.52)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.52)
		tw.chain().tween_callback(puff.queue_free)


func _spawn_steam_geyser_vfx(world_pos: Vector3, scale_mult: float) -> void:
	var geyser := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.72
	cyl.bottom_radius = 0.28
	cyl.height = 3.8
	geyser.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.84, 0.40, 0.88)
	geyser.set_surface_override_material(0, mat)
	add_child(geyser)
	geyser.global_position = world_pos + Vector3(0.0, 1.8 * scale_mult, 0.35)
	geyser.scale = Vector3(0.4 * scale_mult, 0.1, 0.4 * scale_mult)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(geyser, "scale", Vector3(1.1 * scale_mult, 1.1 * scale_mult, 1.1 * scale_mult), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.42).set_delay(0.10)
	tw.chain().tween_callback(geyser.queue_free)


func _spawn_popup(text: String, world_pos: Vector3, color: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 40
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.05, 0.07, 0.10, 0.95)
	lbl.modulate = color
	if _popup_font != null:
		lbl.font = _popup_font
	add_child(lbl)
	lbl.global_position = Vector3(world_pos.x, world_pos.y + 0.8, 0.95)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.0, 0.86).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.86).set_delay(0.26)
	tw.chain().tween_callback(lbl.queue_free)


## ------------------------------------------------------------
## HUD 刷新（04 · 声呐铁鹭 Boss，零扫雷术语）
## ------------------------------------------------------------

func _build_hp_pips() -> void:
	if hp_row == null:
		return
	for c in hp_row.get_children():
		c.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(24, 14)
		pip.color = Color(0.95, 0.32, 0.24)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_player_hud() -> void:
	if player == null:
		return
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.95, 0.32, 0.24) if i < player.hp else Color(0.22, 0.26, 0.30, 0.55)
	if energy_bar != null:
		energy_bar.max_value = player.max_normal_energy
		energy_bar.value = player.normal_energy
	if energy_label != null:
		energy_label.text = "%d" % int(roundf(player.normal_energy))
	if overcharge_label != null:
		overcharge_label.text = "爆槽 %.1f / %d" % [player.overcharge_energy / 100.0, player.overcharge_max]
	if state_label != null:
		state_label.text = "操作：Y 声呐预热 · B 压实包抽核 · LB 吞核/弹反 · LT 全管微爆 · B+LB 撞橙墙扫管 · R 重打"


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	if boss_hp_bar != null:
		boss_hp_bar.max_value = boss.max_hp
		boss_hp_bar.value = boss.hp
	if boss_hp_text != null:
		boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss_phase_label != null:
		boss_phase_label.text = "P2 · 1.0g 真空（开伞零升力）" if boss.phase == 2 else "P1 · 1.0g 增压"
	if pipe_meta_label != null:
		pipe_meta_label.text = "实包 %d · 已预热 %d · 预热主管 %d/2 · 浮核 %d" % [
			get_active_real_lump_count(),
			get_preheated_lump_ids().size(),
			get_preheated_pipe_ids().size(),
			floating_cores.size(),
		]


func _show_toast(msg: String, color: Color = Color(0.95, 0.90, 0.44)) -> void:
	if toast_label == null:
		return
	if _suppress_lt_empty_toast_timer > 0.0 and msg.contains("需要至少 1 格爆槽"):
		return
	toast_label.text = msg
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 3.2


func _apply_cjk_system_font() -> void:
	_popup_font = SystemFont.new()
	_popup_font.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])
	var hud := get_node_or_null("HUD")
	if hud != null:
		_apply_font_recursive(hud, _popup_font)


func _apply_font_recursive(node: Node, fnt: Font) -> void:
	if node is Control:
		(node as Control).add_theme_font_override("font", fnt)
	for child in node.get_children():
		_apply_font_recursive(child, fnt)
