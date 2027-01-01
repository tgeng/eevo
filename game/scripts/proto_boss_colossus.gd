extends Node3D

## 15 · 拼船巨像 Boss（#9 镇核大巨像 — 真结局压轴）舞台总控
## 特点（零胶水消耗 · D-25 / D-48 / D-85）：
## - 金色控制室传送门（左端）或随时按 [Tab] 切换「嵌入式迷你控制室视角」，
##   绝对保留 Boss HP / 阶段 / 胸栓状态且全程不断电（env_power = 1.0）！
## - D-48 双巨爪动画实时将 Boss 舱室拖入 3 个真实物理拓扑槽：
##   [1] 核心 0.0g 增压（默认 · 烈焰护罩）
##   [2] 破口 0.0g 真空抽风（立即熄灭 Phase 1 烈焰护罩！）
##   [3] 外环 2.0g 高重力带（P2 触发 D-85 0.8s 剧震震落 3 栓；P3 压扁巨像 24 HP + 4.0s 金冠跪地！）
## - [T] 冷凝 / 热流切换（ICE + FIRE 热震瞬间裂开 Phase 2 胸舱露出 3 枚黄铜胸栓！）

enum TopologySlot {
	CORE_ZERO_G = 0,
	BREACH_VENT = 1,
	OUTER_HIGH_G = 2,
}

const ARENA_MIN_X: float = -17.0
const ARENA_MAX_X: float = 17.0
const ARENA_MIN_Y: float = 0.0
const ARENA_MAX_Y: float = 18.0
const PLAYER_START_POS := Vector3(-8.8, 3.8, 0.0)
const BOSS_START_POS := Vector3(3.2, 4.6, 0.0)
const DOOR_POS := Vector3(-14.6, 1.8, 0.0)
const GRAVITY_BASE_1G: float = 34.0
const GRAVITY_OUTER_STRENGTH: float = 54.0 # 2.0g 重压体感，同时保留可跳砸胸栓能力
const D48_ANIM_DURATION: float = 1.15
const CONTROL_ROOM_SLOW_SCALE: float = 0.22
const VENT_GUST_DURATION: float = 2.4

const SLOT_LABELS: Array[String] = [
	"核心 0.0g 增压",
	"破口 0.0g 真空抽风",
	"外环 2.0g 高重力",
]


## 嵌入式迷你控制室拓扑图（显示方舟圆截面、3 个槽位、D-48 双巨爪动态夹移 Boss 舱！）
class ArkSchematicCanvas extends Control:
	var active_slot: int = 0
	var display_slot_t: float = 0.0
	var claw_active: bool = false
	var thermal_mode: StringName = &"FIRE"
	var pulse_t: float = 0.0

	func _draw() -> void:
		var c := size * 0.5
		var r_outer: float = minf(size.x, size.y) * 0.43
		var r_mid: float = r_outer * 0.62

		# 方舟圆截面同心环
		draw_arc(c, r_outer, 0.0, TAU, 48, Color(0.95, 0.68, 0.24, 0.55), 3.0, true)
		draw_arc(c, r_mid, 0.0, TAU, 40, Color(0.38, 0.88, 1.0, 0.45), 2.0, true)
		draw_circle(c, 16.0, Color(0.34, 0.90, 1.0, 0.22))

		var slot_pts: Array[Vector2] = [
			c + Vector2(0.0, 0.0),                         # Slot 0: 核心 0.0g
			c + Vector2(r_outer * 0.86, -r_outer * 0.42),  # Slot 1: 破口抽风
			c + Vector2(0.0, r_outer * 0.86),              # Slot 2: 外环 2.0g
		]
		var slot_cols: Array[Color] = [
			Color(0.38, 0.92, 1.0),
			Color(0.76, 0.86, 1.0),
			Color(1.0, 0.56, 0.16),
		]
		var slot_tags: Array[String] = ["1", "2", "3"]
		for i in range(3):
			var p: Vector2 = slot_pts[i]
			var is_cur: bool = (i == active_slot)
			draw_line(c, p, Color(0.90, 0.72, 0.30, 0.28), 2.0)
			draw_circle(p, 18.0 if is_cur else 12.0, slot_cols[i].darkened(0.45))
			draw_arc(p, 18.0 if is_cur else 12.0, 0.0, TAU, 24, slot_cols[i], 3.0 if is_cur else 1.8, true)
			if ThemeDB.fallback_font != null:
				draw_string(ThemeDB.fallback_font, p + Vector2(-5.0, 5.0), slot_tags[i], HORIZONTAL_ALIGNMENT_CENTER, 12.0, 14, Color.WHITE)

		# Boss 舱室块与 D-48 双巨爪动态夹移轨迹
		var cur_pos: Vector2 = slot_pts[clampi(active_slot, 0, 2)]
		var bob: float = sin(pulse_t * 6.0) * (5.0 if claw_active else 1.2)
		var room_rect := Rect2(cur_pos - Vector2(22.0, 14.0), Vector2(44.0, 28.0))
		var room_col: Color = Color(1.0, 0.42, 0.18) if thermal_mode == &"FIRE" else Color(0.34, 0.88, 1.0)
		draw_rect(room_rect, room_col.darkened(0.5), true)
		draw_rect(room_rect, Color(1.0, 0.86, 0.34), false, 2.5)

		var claw_col: Color = Color(1.0, 0.88, 0.32, 0.95) if claw_active else Color(0.92, 0.70, 0.26, 0.55)
		var claw_spread: float = 28.0 - (4.0 if claw_active else 0.0) + bob * 0.25
		# 左/右 D-48 巨爪剪臂
		draw_line(cur_pos + Vector2(-claw_spread - 24.0, -24.0), cur_pos + Vector2(-claw_spread, 0.0), claw_col, 4.0)
		draw_line(cur_pos + Vector2(-claw_spread, -8.0), cur_pos + Vector2(-claw_spread + 6.0, 0.0), claw_col, 3.0)
		draw_line(cur_pos + Vector2(-claw_spread, 8.0), cur_pos + Vector2(-claw_spread + 6.0, 0.0), claw_col, 3.0)

		draw_line(cur_pos + Vector2(claw_spread + 24.0, -24.0), cur_pos + Vector2(claw_spread, 0.0), claw_col, 4.0)
		draw_line(cur_pos + Vector2(claw_spread, -8.0), cur_pos + Vector2(claw_spread - 6.0, 0.0), claw_col, 3.0)
		draw_line(cur_pos + Vector2(claw_spread, 8.0), cur_pos + Vector2(claw_spread - 6.0, 0.0), claw_col, 3.0)


@onready var camera: Camera3D = $Camera3D
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var key_light: DirectionalLight3D = $DirectionalLight3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossColossus = $BossColossus
@onready var decor_root: Node3D = $ArkDecor
@onready var parts_root: Node3D = $ArenaParts
@onready var control_door_zone: Area3D = $ArenaParts/ControlDoorZone
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeText
@onready var env_readout_label: Label = $HUD/TopLeft/Panel/VBox/EnvReadoutLabel
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var pins_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/PinsStatusLabel
@onready var topology_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/TopologyStatusLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var priority_label: Label = $HUD/PriorityBanner/Panel/PriorityLabel
@onready var control_btn: Button = $HUD/TopRight/ButtonRow/ControlButton
@onready var retry_button: Button = $HUD/TopRight/ButtonRow/RetryButton
@onready var control_overlay: PanelContainer = $HUD/ControlRoomOverlay
@onready var slot_btn_0: Button = $HUD/ControlRoomOverlay/VBox/SlotRow/SlotBtn0
@onready var slot_btn_1: Button = $HUD/ControlRoomOverlay/VBox/SlotRow/SlotBtn1
@onready var slot_btn_2: Button = $HUD/ControlRoomOverlay/VBox/SlotRow/SlotBtn2
@onready var thermal_btn: Button = $HUD/ControlRoomOverlay/VBox/ActionRow/ThermalBtn
@onready var close_ctrl_btn: Button = $HUD/ControlRoomOverlay/VBox/ActionRow/CloseBtn
@onready var schematic_host: Control = $HUD/ControlRoomOverlay/VBox/SchematicHost

# 通用 RoomEnv 4 参数（对齐 exp-29，全程 power = 1.0 不停电！）
var env_gravity_g: float = 0.0
var env_pressure: float = 1.0
var env_wind_vec: Vector2 = Vector2.ZERO
var env_power: float = 1.0

# 控制室与拓扑状态（对外可读，供冒烟测试校验）
var current_slot: int = TopologySlot.CORE_ZERO_G
var thermal_mode: StringName = &"FIRE"
var control_room_open: bool = false
var control_room_relocations: int = 0
var thermal_toggle_count: int = 0
var d48_claw_anim_active: bool = false
var d48_claw_anim_timer: float = 0.0
var d48_claw_progress: float = 0.0
var player_in_door_zone: bool = false
var vent_gust_timer: float = 0.0
var thermal_burst_progress: float = 1.0

var _d48_claw_l: Node3D
var _d48_claw_r: Node3D
var _d48_claw_mat: StandardMaterial3D
var _breach_shutter_l: MeshInstance3D
var _breach_shutter_r: MeshInstance3D
var _coolant_mats: Array[StandardMaterial3D] = []
var _gravity_piston_mats: Array[StandardMaterial3D] = []
var _gravity_pistons: Array[MeshInstance3D] = []
var _ark_spoke_root: Node3D
var _thermal_ring: MeshInstance3D
var _thermal_ring_mat: StandardMaterial3D
var _energy_orbs: Array[EnergyOrb] = []
var _schematic: ArkSchematicCanvas
var _wind_streaks: Array[MeshInstance3D] = []
var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont
var _prev_retry_down: bool = false
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _hitstop_active: bool = false
var _hitstop_gen: int = 0
var _anim_time: float = 0.0
var _last_real_usec: int = 0


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_last_real_usec = Time.get_ticks_usec()
	_build_ark_decor_and_d48_claws()
	_build_arena_topology_props()
	_build_grapple_and_orbs()
	_build_wind_streaks()
	_build_schematic_canvas()
	_build_hp_pips()
	_apply_cjk_system_font()

	if player != null:
		player.collision_mask = 1
		player.audio_chime = audio_chime
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_show_toast)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if boss != null:
		boss.audio_chime = audio_chime
		boss.set_player_ref(player)
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.pins_changed.connect(_on_boss_pins_changed)
		boss.shroud_changed.connect(_on_boss_shroud_changed)
		boss.chest_shell_changed.connect(_on_boss_chest_changed)
		boss.boss_feedback.connect(_show_toast)
		boss.camera_shake_requested.connect(_on_camera_shake)
		boss.hitstop_requested.connect(_on_hitstop)
		boss.spawn_orb_requested.connect(_spawn_molten_core_orb)
		boss.spawn_ground_waves_requested.connect(_spawn_ground_waves)
		boss.defeated_signal.connect(_on_boss_defeated)
		boss.wake_up()

	if control_door_zone != null:
		control_door_zone.body_entered.connect(_on_door_entered)
		control_door_zone.body_exited.connect(_on_door_exited)

	if control_btn != null:
		control_btn.pressed.connect(toggle_control_room)
	if retry_button != null:
		retry_button.pressed.connect(reset_fight)
	if slot_btn_0 != null:
		slot_btn_0.pressed.connect(func(): switch_topology_slot(TopologySlot.CORE_ZERO_G))
	if slot_btn_1 != null:
		slot_btn_1.pressed.connect(func(): switch_topology_slot(TopologySlot.BREACH_VENT))
	if slot_btn_2 != null:
		slot_btn_2.pressed.connect(func(): switch_topology_slot(TopologySlot.OUTER_HIGH_G))
	if thermal_btn != null:
		thermal_btn.pressed.connect(toggle_thermal_mode)
	if close_ctrl_btn != null:
		close_ctrl_btn.pressed.connect(func(): set_control_room_open(false))

	if camera != null:
		camera.position = Vector3(0.0, 7.6, 28.5)
		camera.rotation = Vector3.ZERO
		camera.fov = 42.0

	_apply_topology_physics(TopologySlot.CORE_ZERO_G, false)
	set_control_room_open(false)
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("按 [Tab] 或 [1/2/3] 操控双巨爪挪舱！", Color(1.0, 0.90, 0.42))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.physical_keycode == KEY_TAB:
		toggle_control_room()
		get_viewport().set_input_as_handled()
	elif ke.physical_keycode == KEY_ESCAPE and control_room_open:
		set_control_room_open(false)
		get_viewport().set_input_as_handled()
	elif (ke.physical_keycode == KEY_E or ke.physical_keycode == KEY_ENTER) and player_in_door_zone:
		toggle_control_room()
		get_viewport().set_input_as_handled()
	elif ke.physical_keycode == KEY_1:
		switch_topology_slot(TopologySlot.CORE_ZERO_G)
	elif ke.physical_keycode == KEY_2:
		switch_topology_slot(TopologySlot.BREACH_VENT)
	elif ke.physical_keycode == KEY_3:
		switch_topology_slot(TopologySlot.OUTER_HIGH_G)
	elif ke.physical_keycode == KEY_T:
		toggle_thermal_mode()


func _physics_process(delta: float) -> void:
	var now_usec: int = Time.get_ticks_usec()
	var real_dt: float = clampf(float(now_usec - _last_real_usec) / 1000000.0, 0.0, 0.08)
	_last_real_usec = now_usec
	_anim_time += delta
	_toast_timer = maxf(0.0, _toast_timer - real_dt)
	if _toast_timer <= 0.0 and toast_label != null and toast_label.text != "":
		toast_label.text = ""

	var r_down: bool = Input.is_physical_key_pressed(KEY_R)
	if r_down and not _prev_retry_down:
		reset_fight()
		_prev_retry_down = r_down
		return
	_prev_retry_down = r_down

	# LT/Q 爆槽大招完全交由 eevo_player.gd 原生结算（避免重复扣血双触发 bug）

	# D-60 真时停时冻结舞台
	if player != null and player.has_swallowed_projectile:
		_update_camera_shake(real_dt)
		return

	_tick_d48_claws(real_dt if control_room_open else delta)
	_tick_wind_effects(delta)
	_tick_player_reflected_pin_hits()
	_update_environment_visuals(real_dt if control_room_open else delta)
	_update_camera_shake(real_dt)
	_refresh_boss_hud()
	_refresh_player_hud()


## ── 1. 构建方舟背景环与 3D D-48 双巨爪 ──
func _build_ark_decor_and_d48_claws() -> void:
	if decor_root == null:
		return
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.24, 0.34, 0.44)
	ring_mat.metallic = 0.68
	ring_mat.roughness = 0.36
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.92, 0.72, 0.28)
	ring_mat.emission_energy_multiplier = 0.35

	for r_spec in [[10.8, 11.4, -4.1], [15.4, 15.9, -4.6]]:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = float(r_spec[0])
		tm.outer_radius = float(r_spec[1])
		tm.rings = 56
		tm.ring_segments = 12
		ring.mesh = tm
		ring.position = Vector3(0.0, 8.2, float(r_spec[2]))
		ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		ring.set_surface_override_material(0, ring_mat)
		decor_root.add_child(ring)

	# 背景方舟轮毂桁架辐条与星海点缀
	_ark_spoke_root = Node3D.new()
	_ark_spoke_root.name = "ArkSpokes"
	_ark_spoke_root.position = Vector3(0.0, 8.2, -4.45)
	decor_root.add_child(_ark_spoke_root)
	var spoke_m := BoxMesh.new()
	spoke_m.size = Vector3(0.32, 31.2, 0.25)
	for si in range(4):
		var sp := MeshInstance3D.new()
		sp.mesh = spoke_m
		sp.rotation = Vector3(0.0, 0.0, float(si) * PI * 0.25)
		sp.set_surface_override_material(0, ring_mat)
		_ark_spoke_root.add_child(sp)

	var star_mat := StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.albedo_color = Color(0.95, 0.96, 1.0, 0.85)
	var star_m := SphereMesh.new()
	star_m.radius = 0.08
	star_m.height = 0.16
	for st in range(28):
		var star := MeshInstance3D.new()
		star.mesh = star_m
		var sx: float = -16.0 + fmod(float(st) * 7.31, 32.0)
		var sy: float = 2.0 + fmod(float(st) * 4.87, 15.0)
		star.position = Vector3(sx, sy, -4.9)
		star.set_surface_override_material(0, star_mat)
		decor_root.add_child(star)

	# 3D D-48 双巨爪（左右窗外可见，切换拓扑槽位时合拢夹住并滑移舱室！）
	_d48_claw_mat = StandardMaterial3D.new()
	_d48_claw_mat.albedo_color = Color(0.92, 0.70, 0.22)
	_d48_claw_mat.metallic = 0.80
	_d48_claw_mat.roughness = 0.28
	_d48_claw_mat.emission_enabled = true
	_d48_claw_mat.emission = Color(0.98, 0.76, 0.22)
	_d48_claw_mat.emission_energy_multiplier = 0.45

	_d48_claw_l = _build_d48_claw_arm(-1.0)
	_d48_claw_r = _build_d48_claw_arm(1.0)
	_d48_claw_l.name = "D48ClawLeft"
	_d48_claw_r.name = "D48ClawRight"
	_d48_claw_l.add_to_group(&"d48_giant_claws")
	_d48_claw_r.add_to_group(&"d48_giant_claws")
	_d48_claw_l.position = Vector3(-16.2, 8.6, -2.2)
	_d48_claw_r.position = Vector3(16.2, 8.6, -2.2)
	decor_root.add_child(_d48_claw_l)
	decor_root.add_child(_d48_claw_r)


func _build_d48_claw_arm(side: float) -> Node3D:
	var root := Node3D.new()
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(3.8, 0.95, 1.2)
	arm.mesh = am
	arm.position = Vector3(side * 1.9, 0.0, 0.0)
	arm.set_surface_override_material(0, _d48_claw_mat)
	root.add_child(arm)

	var finger_m := BoxMesh.new()
	finger_m.size = Vector3(0.45, 2.2, 1.1)
	for y_s in [-1.0, 1.0]:
		var f := MeshInstance3D.new()
		f.mesh = finger_m
		f.position = Vector3(side * 0.25, y_s * 1.25, 0.0)
		f.rotation = Vector3(0.0, 0.0, side * y_s * -0.45)
		f.set_surface_override_material(0, _d48_claw_mat)
		root.add_child(f)
	return root


func _build_arena_topology_props() -> void:
	if decor_root == null:
		return
	# 1. 顶部太空破口虹膜闸门（切 [2] 破口真空时向两侧拉开，露出深空泄压！）
	var shutter_mat := StandardMaterial3D.new()
	shutter_mat.albedo_color = Color(0.28, 0.34, 0.42)
	shutter_mat.metallic = 0.72
	shutter_mat.roughness = 0.32
	var sh_mesh := BoxMesh.new()
	sh_mesh.size = Vector3(7.4, 0.72, 2.2)
	_breach_shutter_l = MeshInstance3D.new()
	_breach_shutter_l.name = "BreachShutterL"
	_breach_shutter_l.mesh = sh_mesh
	_breach_shutter_l.position = Vector3(-3.7, 17.65, -0.4)
	_breach_shutter_l.set_surface_override_material(0, shutter_mat)
	decor_root.add_child(_breach_shutter_l)

	_breach_shutter_r = MeshInstance3D.new()
	_breach_shutter_r.name = "BreachShutterR"
	_breach_shutter_r.mesh = sh_mesh
	_breach_shutter_r.position = Vector3(3.7, 17.65, -0.4)
	_breach_shutter_r.set_surface_override_material(0, shutter_mat)
	decor_root.add_child(_breach_shutter_r)

	# 2. 左右冷热管道（[T] 切换时明显在炙热熔橙与冰霜青蓝之间切换）
	_coolant_mats.clear()
	var pipe_m := CylinderMesh.new()
	pipe_m.top_radius = 0.34
	pipe_m.bottom_radius = 0.34
	pipe_m.height = 16.5
	var band_m := TorusMesh.new()
	band_m.inner_radius = 0.36
	band_m.outer_radius = 0.50
	band_m.rings = 18
	band_m.ring_segments = 8
	for side in [-1.0, 1.0]:
		var pipe := MeshInstance3D.new()
		pipe.mesh = pipe_m
		pipe.position = Vector3(side * 16.4, 9.0, -1.6)
		pipe.set_surface_override_material(0, shutter_mat)
		decor_root.add_child(pipe)
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(1.0, 0.44, 0.14)
		cmat.emission_enabled = true
		cmat.emission = Color(1.0, 0.40, 0.10)
		cmat.emission_energy_multiplier = 2.2
		_coolant_mats.append(cmat)
		for by in [3.5, 7.2, 10.9, 14.6]:
			var band := MeshInstance3D.new()
			band.mesh = band_m
			band.position = Vector3(side * 16.4, by, -1.6)
			band.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			band.set_surface_override_material(0, cmat)
			decor_root.add_child(band)

	# 3. 地面外环高重力离心活塞阵（z=-1.6 背景层绝不绊倒地面胸栓！）
	_gravity_pistons.clear()
	_gravity_piston_mats.clear()
	var pm := BoxMesh.new()
	pm.size = Vector3(2.2, 0.85, 0.9)
	for px in [-12.0, -7.2, -2.4, 2.4, 7.2, 12.0]:
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.32, 0.36, 0.44)
		pmat.metallic = 0.72
		pmat.emission_enabled = true
		pmat.emission = Color(1.0, 0.52, 0.14)
		pmat.emission_energy_multiplier = 0.15
		var p := MeshInstance3D.new()
		p.mesh = pm
		p.position = Vector3(px, 0.12, -1.65)
		p.set_surface_override_material(0, pmat)
		decor_root.add_child(p)
		_gravity_pistons.append(p)
		_gravity_piston_mats.append(pmat)

	# 4. 热震冲击扩散环
	_thermal_ring_mat = StandardMaterial3D.new()
	_thermal_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_thermal_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_thermal_ring_mat.albedo_color = Color(0.42, 0.94, 1.0, 0.0)
	_thermal_ring = MeshInstance3D.new()
	var trm := TorusMesh.new()
	trm.inner_radius = 1.6
	trm.outer_radius = 2.05
	trm.rings = 40
	trm.ring_segments = 10
	_thermal_ring.mesh = trm
	_thermal_ring.position = Vector3(3.2, 7.0, 1.0)
	_thermal_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_thermal_ring.set_surface_override_material(0, _thermal_ring_mat)
	_thermal_ring.visible = false
	decor_root.add_child(_thermal_ring)


## 构建 4 个黄铜拉环（RT/U，解决真空失重 D-92 机动与高重力走位）、2 座侧台与 2 颗普通回蓝珠（D-30）
func _build_grapple_and_orbs() -> void:
	if parts_root == null:
		return
	var anchor_positions: Array[Vector3] = [
		Vector3(-10.5, 9.2, 0.0),
		Vector3(-4.4, 11.4, 0.0),
		Vector3(4.4, 11.4, 0.0),
		Vector3(10.5, 9.2, 0.0),
	]
	for i in range(anchor_positions.size()):
		var anchor := GrappleAnchor.new()
		anchor.name = "GrappleAnchor_%d" % i
		anchor.position = anchor_positions[i]
		parts_root.add_child(anchor)

	# 两侧高处检修台（避开中央 [-11, 11] 地面砸栓区与左侧金门）
	var plat_mat := StandardMaterial3D.new()
	plat_mat.albedo_color = Color(0.24, 0.30, 0.38)
	plat_mat.metallic = 0.65
	plat_mat.roughness = 0.42
	var plat_mesh := BoxMesh.new()
	plat_mesh.size = Vector3(3.4, 0.48, 2.2)
	var plat_shape := BoxShape3D.new()
	plat_shape.size = Vector3(3.4, 0.48, 2.2)
	for side in [-1.0, 1.0]:
		var wall := WallSurface.new()
		wall.name = "Catwalk_%s" % ("L" if side < 0.0 else "R")
		wall.surface_kind = WallSurface.SurfaceKind.IRON
		wall.position = Vector3(side * 14.2, 4.4, 0.0)
		var col := CollisionShape3D.new()
		col.shape = plat_shape
		wall.add_child(col)
		var mesh := MeshInstance3D.new()
		mesh.mesh = plat_mesh
		mesh.set_surface_override_material(0, plat_mat)
		wall.add_child(mesh)
		parts_root.add_child(wall)

	# 2 颗普通回蓝能量球（5s 重生，绝不产爆槽，保障 D-92 真空零软锁！）
	_energy_orbs.clear()
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = Color(0.36, 0.94, 1.0)
	orb_mat.emission_enabled = true
	orb_mat.emission = Color(0.28, 0.90, 1.0)
	orb_mat.emission_energy_multiplier = 2.6
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.38
	orb_mesh.height = 0.76
	var orb_shape := SphereShape3D.new()
	orb_shape.radius = 0.62
	for ox in [-12.2, 12.2]:
		var orb := EnergyOrb.new()
		orb.name = "CoreEnergyOrb_%s" % ("L" if ox < 0.0 else "R")
		orb.restore_amount = 45.0
		orb.respawn_time = 5.0
		orb.position = Vector3(ox, 5.9, 0.0)
		var col := CollisionShape3D.new()
		col.shape = orb_shape
		orb.add_child(col)
		var vis := Node3D.new()
		vis.name = "VisualRoot"
		var om := MeshInstance3D.new()
		om.mesh = orb_mesh
		om.set_surface_override_material(0, orb_mat)
		vis.add_child(om)
		orb.add_child(vis)
		parts_root.add_child(orb)
		_energy_orbs.append(orb)


func _build_wind_streaks() -> void:
	_wind_streaks.clear()
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.84, 0.94, 1.0, 0.55)
	var bm := BoxMesh.new()
	bm.size = Vector3(3.8, 0.08, 0.08)
	for i in range(14):
		var s := MeshInstance3D.new()
		s.mesh = bm
		s.position = Vector3(lerpf(-15.0, 15.0, float(i) / 13.0), fmod(float(i) * 2.1, 14.0) + 1.5, 0.4)
		s.set_surface_override_material(0, smat)
		s.visible = false
		decor_root.add_child(s)
		_wind_streaks.append(s)


func _build_schematic_canvas() -> void:
	if schematic_host == null:
		return
	_schematic = ArkSchematicCanvas.new()
	_schematic.set_anchors_preset(Control.PRESET_FULL_RECT)
	schematic_host.add_child(_schematic)


## ── 2. 控制室开关与 D-48 拓扑槽位切换（绝不重置 Boss HP 或断电！）──
func toggle_control_room() -> void:
	set_control_room_open(not control_room_open)


func set_control_room_open(open_state: bool) -> void:
	control_room_open = open_state
	if control_overlay != null:
		control_overlay.visible = open_state
	if camera != null:
		camera.position.z = 32.0 if open_state else 28.5
	# 打开控制室时开启战术慢动作（0.22x），避免玩家查看蓝图/点按钮时白挨打；绝不覆盖 D-60 真时停！
	if player == null or not player.has_swallowed_projectile:
		Engine.time_scale = CONTROL_ROOM_SLOW_SCALE if open_state else 1.0


## D-85 外部拼舱统一生态接口（重力 / 真空）
func set_chamber_gravity(gravity_g: float) -> void:
	env_gravity_g = maxf(0.0, gravity_g)
	if player != null:
		player.gravity_strength = 0.0 if env_gravity_g < 0.15 else GRAVITY_BASE_1G * minf(env_gravity_g, 1.65)
	if boss != null:
		boss.apply_room_env(env_gravity_g, env_pressure)


func set_vacuum_mode(vacuum: bool) -> void:
	env_pressure = 0.0 if vacuum else 1.0
	if player != null:
		player.set_in_vacuum(vacuum)
	if vacuum:
		vent_gust_timer = VENT_GUST_DURATION
		env_wind_vec = Vector2(3.0, 9.5)
	else:
		vent_gust_timer = 0.0
		env_wind_vec = Vector2.ZERO
	if boss != null:
		boss.apply_room_env(env_gravity_g, env_pressure)


func switch_topology_slot(slot_idx: int) -> void:
	var target: int = clampi(slot_idx, 0, 2)
	if target == current_slot:
		return
	current_slot = target
	control_room_relocations += 1
	d48_claw_anim_active = true
	d48_claw_anim_timer = D48_ANIM_DURATION
	d48_claw_progress = 0.0
	_apply_topology_physics(target, true)
	if audio_chime != null:
		audio_chime.play_iron_clang()
	_refresh_boss_hud()


func _apply_topology_physics(slot_idx: int, notify: bool) -> void:
	current_slot = clampi(slot_idx, 0, 2)
	env_power = 1.0 # 终局舱全程供电不断灯！
	match current_slot:
		TopologySlot.CORE_ZERO_G:
			env_gravity_g = 0.0
			env_pressure = 1.0
			env_wind_vec = Vector2.ZERO
			vent_gust_timer = 0.0
			if player != null:
				player.gravity_strength = 0.0
				player.set_in_vacuum(false)
			if notify:
				_show_toast("D-48 双巨爪已移入 [1] 核心 0.0g 增压带！", Color(0.46, 0.94, 1.0))
		TopologySlot.BREACH_VENT:
			env_gravity_g = 0.0
			env_pressure = 0.0
			# 破口开闸产生 2.4s 向上泄压抽风（把火焰残渣抽向顶空星空，不把无阻力主角死死吹进墙角！）
			env_wind_vec = Vector2(2.5, 9.5)
			vent_gust_timer = VENT_GUST_DURATION
			if player != null:
				player.gravity_strength = 0.0
				player.set_in_vacuum(true)
			if notify:
				_show_toast("D-48 双巨爪接通 [2] 破口星空真空！烈焰熄灭（靠 RB/RT 机动）！", Color(0.76, 0.90, 1.0))
		TopologySlot.OUTER_HIGH_G:
			env_gravity_g = 2.0
			env_pressure = 1.0
			env_wind_vec = Vector2.ZERO
			vent_gust_timer = 0.0
			if player != null:
				player.gravity_strength = GRAVITY_OUTER_STRENGTH
				player.set_in_vacuum(false)
			if notify:
				_show_toast("D-48 双巨爪已甩入 [3] 外环 2.0g 高重力带！", Color(1.0, 0.68, 0.22))

	if boss != null:
		boss.apply_room_env(env_gravity_g, env_pressure)


## 冷却 / 热流切换（ICE + FIRE 热震瞬间裂开 Phase 2 胸舱！）
func toggle_thermal_mode() -> void:
	thermal_toggle_count += 1
	thermal_mode = &"ICE" if thermal_mode == &"FIRE" else &"FIRE"
	thermal_burst_progress = 0.0
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
	if boss != null:
		var cracked: bool = boss.trigger_thermal_shock()
		if cracked:
			_on_camera_shake(0.32, 0.24)
			if audio_chime != null:
				audio_chime.play_heavy_clash_boom()
	_refresh_boss_hud()


func _tick_d48_claws(delta: float) -> void:
	if d48_claw_anim_active:
		d48_claw_anim_timer = maxf(0.0, d48_claw_anim_timer - delta)
		d48_claw_progress = 1.0 - (d48_claw_anim_timer / D48_ANIM_DURATION)
		if d48_claw_anim_timer <= 0.0:
			d48_claw_anim_active = false
			d48_claw_progress = 1.0
	if _d48_claw_l != null and _d48_claw_r != null:
		var clamp_offset: float = 13.8 if d48_claw_anim_active else 16.2
		var target_y: float = 8.6
		if current_slot == TopologySlot.BREACH_VENT:
			target_y = 11.4
		elif current_slot == TopologySlot.OUTER_HIGH_G:
			target_y = 5.4
		_d48_claw_l.position = _d48_claw_l.position.lerp(Vector3(-clamp_offset, target_y, -2.2), clampf(delta * 5.0, 0.0, 1.0))
		_d48_claw_r.position = _d48_claw_r.position.lerp(Vector3(clamp_offset, target_y, -2.2), clampf(delta * 5.0, 0.0, 1.0))
		_d48_claw_mat.emission_energy_multiplier = 2.4 if d48_claw_anim_active else 0.45

	if _schematic != null:
		_schematic.active_slot = current_slot
		_schematic.claw_active = d48_claw_anim_active
		_schematic.thermal_mode = thermal_mode
		_schematic.pulse_t = _anim_time
		_schematic.queue_redraw()


func _tick_wind_effects(delta: float) -> void:
	var in_vac: bool = env_pressure <= 0.1
	if vent_gust_timer > 0.0:
		vent_gust_timer = maxf(0.0, vent_gust_timer - delta)
		if vent_gust_timer <= 0.0:
			env_wind_vec = Vector2.ZERO
	var gust_active: bool = in_vac and vent_gust_timer > 0.0
	for i in range(_wind_streaks.size()):
		var s := _wind_streaks[i]
		s.visible = in_vac
		if in_vac:
			s.rotation.z = PI * 0.42
			var spd: float = 16.0 if gust_active else 3.2
			s.position.y += spd * delta
			s.position.x += (2.5 if gust_active else 0.4) * delta
			if s.position.y > 17.5:
				s.position.y = 1.2
				s.position.x = lerpf(-12.0, 12.0, float(i) / 13.0)
	# 仅在 2.4s 破口开闸泄压期间轻柔向上泄气，不把零阻力玩家永久吹死在墙角（D-92）！
	if gust_active and player != null and player.current_state != EevoPlayer.MoveState.MAGNET:
		player.velocity.y = clampf(player.velocity.y + 1.8 * delta, -12.0, 9.5)


## 额外检测玩家吞弹反吐光弹（D-60）及低速/空中 B 黑铁球命中胸栓（ChestPinEntity 无物理体），确保砸栓丝滑！
func _tick_player_reflected_pin_hits() -> void:
	if boss == null or not boss.chest_open or boss.pins_broken >= BossColossus.TOTAL_PINS:
		return
	var pins := boss.get_chest_pins()
	# D-60 反射弹命中胸栓
	for pnode in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		var proj := pnode as EnemyProjectile
		if proj == null or not proj.is_player_reflected or proj.is_queued_for_deletion():
			continue
		for pin in pins:
			if pin.is_defeated or not pin.visible:
				continue
			var dxy: float = Vector2(proj.global_position.x - pin.global_position.x, proj.global_position.y - pin.global_position.y).length()
			if dxy <= 1.25:
				pin.take_damage(4, proj.velocity.normalized(), false, true, &"swallow_shot")
				proj.queue_free()
				break

	# 地面低速滚 B 黑铁球 OR 空中高速 B+RB 撞击未震落胸栓！
	if player != null and (player.current_state == EevoPlayer.MoveState.IRON_BALL or player.current_state == EevoPlayer.MoveState.IRON_JET):
		for pin in pins:
			if pin.is_defeated or not pin.visible:
				continue
			if not pin.on_floor and player.velocity.length() < 3.5:
				continue
			var pdxy: float = Vector2(player.global_position.x - pin.global_position.x, player.global_position.y - pin.global_position.y).length()
			if pdxy <= 1.25:
				pin.take_damage(4, player.velocity.normalized(), false, true, &"iron_smash")
				break


## P3 高重力震地双波（严格遵守 D-87：BossGroundWave can_parry=false, can_swallow=false，只能跳躲！）
func _spawn_ground_waves(origin_x: float) -> void:
	for dir_x in [-1.0, 1.0]:
		var wave := BossGroundWave.new()
		wave.name = "ColossusGroundWave_%s" % ("L" if dir_x < 0.0 else "R")
		wave.can_parry = false
		wave.can_swallow = false
		wave.setup_wave(dir_x, 9.2, boss, ARENA_MIN_X + 0.6, ARENA_MAX_X - 0.6)
		add_child(wave)
		wave.global_position = Vector3(origin_x + dir_x * 1.6, 0.0, 0.0)


func _spawn_molten_core_orb(origin: Vector3, vel: Vector3) -> void:
	var proj := EnemyProjectile.new()
	proj.name = "MoltenCoreOrb"
	proj.can_swallow = true
	proj.owner_enemy = boss
	proj.velocity = vel
	proj.damage = BossColossus.SWALLOW_ORB_DAMAGE
	proj.hit_source = &"swallow_shot"

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.42
	col.shape = sph
	proj.add_child(col)

	var mesh := MeshInstance3D.new()
	mesh.name = "OrbMesh"
	var sm := SphereMesh.new()
	sm.radius = 0.42
	sm.height = 0.84
	mesh.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.56, 0.14)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.48, 0.08)
	mat.emission_energy_multiplier = 3.2
	mesh.set_surface_override_material(0, mat)
	proj.add_child(mesh)

	add_child(proj)
	proj.global_position = origin


func _update_environment_visuals(delta: float) -> void:
	if _ark_spoke_root != null:
		var spin_spd: float = 0.04 if current_slot == TopologySlot.CORE_ZERO_G else (0.18 if current_slot == TopologySlot.OUTER_HIGH_G else 0.02)
		_ark_spoke_root.rotation.z += delta * spin_spd

	# 顶部破口闸门开合动画（Slot 1 真空破口完全打开！）
	if _breach_shutter_l != null and _breach_shutter_r != null:
		var open_x: float = 11.2 if current_slot == TopologySlot.BREACH_VENT else 3.7
		_breach_shutter_l.position.x = lerpf(_breach_shutter_l.position.x, -open_x, clampf(delta * 4.5, 0.0, 1.0))
		_breach_shutter_r.position.x = lerpf(_breach_shutter_r.position.x, open_x, clampf(delta * 4.5, 0.0, 1.0))

	# 左右冷热管道着色
	var pipe_col := Color(1.0, 0.42, 0.14) if thermal_mode == &"FIRE" else Color(0.32, 0.90, 1.0)
	for cmat in _coolant_mats:
		cmat.albedo_color = cmat.albedo_color.lerp(pipe_col, clampf(delta * 7.0, 0.0, 1.0))
		cmat.emission = cmat.albedo_color

	# 外环 2.0g 离心活塞阵亮起脉冲
	var high_g: bool = current_slot == TopologySlot.OUTER_HIGH_G
	for pi in range(_gravity_piston_mats.size()):
		var pmat := _gravity_piston_mats[pi]
		pmat.emission_energy_multiplier = lerpf(pmat.emission_energy_multiplier, 2.2 if high_g else 0.12, clampf(delta * 5.0, 0.0, 1.0))
		_gravity_pistons[pi].position.y = lerpf(_gravity_pistons[pi].position.y, 0.34 if high_g else 0.10, clampf(delta * 6.0, 0.0, 1.0))

	# 热震扩散环
	if _thermal_ring != null:
		if thermal_burst_progress < 1.0:
			thermal_burst_progress = minf(1.0, thermal_burst_progress + delta * 1.8)
			_thermal_ring.visible = true
			var rs: float = lerpf(0.8, 7.5, thermal_burst_progress)
			_thermal_ring.scale = Vector3(rs, rs, 1.0)
			_thermal_ring_mat.albedo_color = Color(pipe_col.r, pipe_col.g, pipe_col.b, (1.0 - thermal_burst_progress) * 0.85)
		else:
			_thermal_ring.visible = false

	if world_env != null and world_env.environment != null:
		var target_bg := Color(0.055, 0.085, 0.13)
		if boss != null and boss.victory_cradle_active:
			target_bg = Color(0.11, 0.10, 0.07)
		elif current_slot == TopologySlot.BREACH_VENT:
			target_bg = Color(0.03, 0.05, 0.10)
		elif current_slot == TopologySlot.OUTER_HIGH_G:
			target_bg = Color(0.12, 0.065, 0.04)
		world_env.environment.background_color = world_env.environment.background_color.lerp(target_bg, clampf(delta * 3.0, 0.0, 1.0))

	if key_light != null:
		var target_col := Color(1.0, 0.94, 0.84)
		if current_slot == TopologySlot.BREACH_VENT:
			target_col = Color(0.76, 0.88, 1.0)
		elif current_slot == TopologySlot.OUTER_HIGH_G:
			target_col = Color(1.0, 0.78, 0.48)
		elif boss != null and boss.victory_cradle_active:
			target_col = Color(1.0, 0.92, 0.68)
		key_light.light_color = key_light.light_color.lerp(target_col, clampf(delta * 3.0, 0.0, 1.0))


func _on_door_entered(body: Node3D) -> void:
	if body == player:
		player_in_door_zone = true
		_show_toast("金色控制室门：按 [E / Tab] 切换控制室视角！", Color(1.0, 0.88, 0.34))


func _on_door_exited(body: Node3D) -> void:
	if body == player:
		player_in_door_zone = false


func reset_fight() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	_hitstop_gen += 1
	for p in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(p):
			p.queue_free()
	control_room_relocations = 0
	thermal_toggle_count = 0
	thermal_mode = &"FIRE"
	vent_gust_timer = 0.0
	thermal_burst_progress = 1.0
	d48_claw_anim_active = false
	d48_claw_anim_timer = 0.0
	d48_claw_progress = 0.0
	for orb in _energy_orbs:
		if is_instance_valid(orb):
			orb.reset_orb()
	set_control_room_open(false)
	_apply_topology_physics(TopologySlot.CORE_ZERO_G, false)
	if player != null:
		player.reset_for_playground(PLAYER_START_POS)
		player.gravity_strength = 0.0
		player.set_in_vacuum(false)
	if boss != null:
		boss.reset_boss(BOSS_START_POS)
		boss.apply_room_env(env_gravity_g, env_pressure)
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重置拼船巨像真结局战（150/150 · 核心 0.0g 增压）", Color(1.0, 0.88, 0.36))


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or (player != null and player.has_swallowed_projectile):
		return
	_hitstop_active = true
	_hitstop_gen += 1
	var my_gen: int = _hitstop_gen
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	if my_gen != _hitstop_gen:
		return
	_hitstop_active = false
	if is_inside_tree() and (player == null or not player.has_swallowed_projectile):
		Engine.time_scale = CONTROL_ROOM_SLOW_SCALE if control_room_open else 1.0


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	var base_z: float = 32.0 if control_room_open else 28.5
	var base := Vector3(0.0, 7.6, base_z)
	if _shake_timer > 0.0 and _shake_duration > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var amp: float = _shake_strength * (_shake_timer / _shake_duration)
		camera.position = base + Vector3(sin(_anim_time * 91.0) * amp, cos(_anim_time * 77.0) * amp, 0.0)
	else:
		camera.position = camera.position.lerp(base, clampf(delta * 8.0, 0.0, 1.0))


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(0.95, 0.96, 1.0, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.65, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(_new_phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_pins_changed(_broken: int, _total: int, _on_floor: bool) -> void:
	_refresh_boss_hud()


func _on_boss_shroud_changed(_active: bool, _snuffed: bool) -> void:
	_refresh_boss_hud()


func _on_boss_chest_changed(_cracked: bool, _open: bool) -> void:
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	_refresh_boss_hud()
	_show_toast("✓ 真结局 · 拼船巨像化作宁静黄金摇篮，先代 eevo 瓷盔齐亮围绕（按 R 重温）", Color(1.0, 0.92, 0.56))


## ── 3. HUD 与中文字体 ──
func _build_hp_pips() -> void:
	if hp_row == null:
		return
	for c in hp_row.get_children():
		c.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 13)
		pip.color = Color(0.35, 0.95, 1.0)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_player_hud() -> void:
	if player == null:
		return
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.92, 0.35, 0.26) if i < player.hp else Color(0.22, 0.25, 0.32, 0.7)
	if energy_bar != null:
		energy_bar.max_value = maxf(1.0, player.max_normal_energy)
		energy_bar.value = player.normal_energy
	if energy_label != null:
		energy_label.text = "%d" % int(roundf(player.normal_energy))
	if overcharge_text != null:
		overcharge_text.text = "爆槽 %.1f / %d" % [player.overcharge_energy / 100.0, player.overcharge_max]
	if env_readout_label != null:
		var air_txt: String = "真空" if env_pressure <= 0.1 else "增压"
		env_readout_label.text = "拓扑：%s · %.1fg · %s · 热态 %s" % [SLOT_LABELS[current_slot], env_gravity_g, air_txt, ("烈焰 FIRE" if thermal_mode == &"FIRE" else "液氮 ICE")]
	if state_label != null:
		state_label.text = "状态：" + player.get_state_label_text()


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	if boss_hp_bar != null:
		boss_hp_bar.max_value = boss.max_hp
		boss_hp_bar.value = boss.hp
	if boss_hp_text != null:
		boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss_phase_label != null:
		if boss.is_defeated:
			boss_phase_label.text = "✓ 真结局 · 黄金摇篮"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.56))
		elif boss.phase == 1:
			boss_phase_label.text = "P1 · 烈焰护罩" if boss.shroud_active else "P1 · 护罩已熄"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.58, 0.22))
		elif boss.phase == 2:
			boss_phase_label.text = "P2 · 三枚胸栓 (D-85)"
			boss_phase_label.add_theme_color_override("font_color", Color(0.46, 0.94, 1.0))
		else:
			boss_phase_label.text = "P3 · 外环高重力压扁"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.26))
	if pins_status_label != null:
		var floor_tag: String = "（已震落地面）" if boss.pins_on_floor and boss.pins_broken < BossColossus.TOTAL_PINS else ""
		pins_status_label.text = "pins %d/3%s" % [boss.pins_broken, floor_tag]
	if topology_status_label != null:
		topology_status_label.text = "槽位：%s | 热态：%s" % [SLOT_LABELS[current_slot], String(thermal_mode)]
	if boss_state_label != null:
		boss_state_label.text = boss.get_state_display_text()
	if priority_label != null:
		priority_label.text = boss.get_priority_hint_text()
	if thermal_btn != null:
		thermal_btn.text = "[T] 热震切换（当前：%s → %s）" % [("FIRE 熔流" if thermal_mode == &"FIRE" else "ICE 液氮"), ("ICE" if thermal_mode == &"FIRE" else "FIRE")]


func _show_toast(message: String, color: Color) -> void:
	if toast_label == null:
		return
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 3.6


func _create_cjk_system_font() -> SystemFont:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])
	return sf


func _apply_cjk_system_font() -> void:
	if _sys_font == null:
		return
	_apply_font_recursive(self)


func _apply_font_recursive(node: Node) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", _sys_font)
	elif node is Button:
		(node as Button).add_theme_font_override("font", _sys_font)
	elif node is Label3D:
		(node as Label3D).font = _sys_font
	for child in node.get_children():
		_apply_font_recursive(child)
