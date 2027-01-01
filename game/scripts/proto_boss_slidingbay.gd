extends Node3D

## W-5「拼房坦克 Boss」（13 · 总调配压铸闸卫）3×2 模块化坞总控
## 场地：27.0m × 16.0m 1.0g 自包含 3 列 × 2 行调配舱（每格 9.0m × 8.0m，4.4m 高贯通门洞，外框 SOLID(0)）
## - 5 间可滑行舱室 + 1 个空滑槽（由背景巨型 D-48 剪影抓爪物理拖拽！）
##   - Room 0: ① 增压鼓风舱（青白鼓风机）
##   - Room 1: ③ 泄压真空舱（内嵌黄铜爬梯/踏板，0 蓝永不软锁！）
##   - Room 2 & 4: ② / ⑤ 高压电容舱（琥珀紫高压电弧线圈）
##   - Room 3: ④ 中立检修舱（瓷白中立检修湾）
## - 严格禁用节点重挂父级：滑房通过平滑移动 + last_step_delta 同步玩家与 Boss 位置，并附 0.3s 琥珀预警 + 0.15s 防夹弹开护栏！
## - 单键极简移房：全场永远只高亮 1 个相邻滑轨锁（亮黄目标框），Y 呼唤 D-48 外爪（0 耗蓝）或 D-60 远射滑轨锁！
## - 风电双态连套：
##   - ①鼓风 + ③真空 同排无隔挡 → 压差飓风轰墙 14 HP + 2.2s 晕眩 → Boss 立刻切「配重重甲态」（100% 免风！）
##   - ②/⑤ 高压电容舱滑至 Boss 邻格 → 高压电弧劈甲 12 HP + 2.4s 脆甲窗（可再吹飓风！连套 = 26 HP！）
## - LT（1 爆槽）：强制邻舱满功率爆闪电焊定身 2.2s（拦截 EevoPlayer 默认大招，避免双扣！）

const DOCK_MIN_X: float = -13.5
const DOCK_MAX_X: float = 13.5
const DOCK_MIN_Y: float = 0.0
const DOCK_MAX_Y: float = 16.0
const GRID_COLS: int = 3
const GRID_ROWS: int = 2
const CELL_W: float = 9.0
const CELL_H: float = 8.0
const DOOR_HEIGHT: float = 4.4

const SLIDE_WARN_DURATION: float = 0.30
const SLIDE_MOVE_DURATION: float = 0.38
const ANTI_PINCH_PUSH_DURATION: float = 0.15
const D60_REMOTE_LOCK_RADIUS: float = 1.85
const P2_EMPTY_RED_LOCK_DURATION: float = 3.0
const P2_EMPTY_RED_LOCK_INTERVAL: float = 11.0
const PRESSURE_COOLDOWN: float = 2.0
const ARC_COOLDOWN: float = 1.6
const MAX_WEDGES: int = 2
const WEDGE_SHATTER_ENERGY: float = 20.0
const HIJACK_CANCEL_ENERGY: float = 15.0
const ESCAPE_HOLD_DURATION: float = 0.60
const LT_WELD_STUN_DUR: float = 2.2
const BASE_GRAVITY: float = 34.0
const OPENING_DEMO_DURATION: float = 1.8
const OUTER_LADDER_SAFE_X: float = 12.10

const PLAYER_START_POS := Vector3(-8.2, 0.85, 0.0)
const BOSS_START_POS := Vector3(1.8, 0.0, 0.0)

# 初始 3×2 调配坞布局（去华容道数字皮 D-75，全部用大白话船舱职能命名）：
# 上排: [中立检修舱 (0,1)] [空槽 (1,1)]     [上高压电舱 (2,1)]
# 下排: [左鼓风机舱 (0,0)] [下高压电舱 (1,0)] [右抽气舱 (2,0)]
# → 开局只需按 1 次 Y 把「下高压电舱」滑进上方空槽，下排立刻打通「鼓风机 + 空槽 + 抽气舱」压差飓风轰 14 HP！
#   再按 1 次 Y 滑回下排邻格，立刻电劈蓝甲 12 HP → 总计 26 HP 连套！
const INITIAL_ROOM_SPECS: Array[Dictionary] = [
	{"id": 0, "kind": &"blower", "label": "鼓风机舱", "col": 0, "row": 0, "color": Color(0.32, 0.90, 1.0)},
	{"id": 1, "kind": &"vacuum", "label": "抽气真空舱", "col": 2, "row": 0, "color": Color(0.24, 0.62, 0.88)},
	{"id": 2, "kind": &"capacitor", "label": "上高压电舱", "col": 2, "row": 1, "color": Color(0.82, 0.44, 1.0)},
	{"id": 3, "kind": &"neutral", "label": "中立检修舱", "col": 0, "row": 1, "color": Color(0.86, 0.89, 0.92)},
	{"id": 4, "kind": &"capacitor", "label": "下高压电舱", "col": 1, "row": 0, "color": Color(1.0, 0.62, 0.24)},
]
const INITIAL_EMPTY_CELL := Vector2i(1, 1)

enum SlideState { IDLE, WARN, SLIDING }

@onready var camera: Camera3D = $Camera3D
@onready var dock_light: DirectionalLight3D = $DirectionalLight3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossSlidingBay = $BossSlidingBay
@onready var dock_parts: Node3D = $DockParts
@onready var rooms_root: Node3D = $DockParts/SlidingRooms
@onready var escape_zone: Area3D = $DockParts/EscapeZone
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeText
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var bay_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BayStatusLabel
@onready var combo_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/ComboStatusLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var priority_label: Label = $HUD/TopCenterBanner/Panel/PriorityLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton

# 对外可读核心状态（供 HUD 与冒烟测试校验）
var rooms: Array[Dictionary] = []
var empty_cell: Vector2i = INITIAL_EMPTY_CELL
var slide_state: SlideState = SlideState.IDLE
var sliding_room_id: int = -1
var slide_from_cell := Vector2i.ZERO
var slide_to_cell := Vector2i.ZERO
var slide_timer: float = 0.0
var anti_pinch_timer: float = 0.0
var highlighted_room_id: int = -1
var empty_slot_red_lock_timer: float = 0.0
var pressure_burst_active_timer: float = 0.0
var pressure_cooldown: float = 0.0
var arc_cooldown: float = 0.0
var last_slid_room_id: int = -1
var last_slid_fresh: bool = false
var chamber_gravity_ratio: float = 1.0
var chamber_in_vacuum: bool = false
var opening_demo_timer: float = OPENING_DEMO_DURATION

# 统计指标
var slides_completed: int = 0
var y_slides_count: int = 0
var d60_remote_slides: int = 0
var boss_hijack_slides: int = 0
var hijacks_cancelled_by_player: int = 0
var anti_pinch_pushes: int = 0
var hurricanes_fired: int = 0
var arc_shatters_fired: int = 0
var lt_welds_triggered: int = 0
var wedges_destroyed: int = 0
var vacuum_chime_blocked_count: int = 0
var combo_chain_count: int = 0
var red_locks_triggered: int = 0
var last_chain_damage: int = 0

var _p2_lock_cd: float = P2_EMPTY_RED_LOCK_INTERVAL
var _prev_retry_down: bool = false
var _prev_ultimate_down: bool = false
var _pending_restore_oc: float = -1.0
var _player_in_escape_zone: bool = false
var _escape_hold_timer: float = 0.0
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _hitstop_active: bool = false
var _anim_time: float = 0.0
var _last_hurricane_time: float = -10.0

var _wedges: Array[Dictionary] = []
var _fx_nodes: Array[Dictionary] = []
var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont

# 背景巨型 D-48 剪影抓爪 & 空滑槽警示框 & 风电光束节点
var _d48_claw: Node3D
var _d48_jaw_l: MeshInstance3D
var _d48_jaw_r: MeshInstance3D
var _empty_warn_frame: Node3D
var _empty_warn_mat: StandardMaterial3D
var _hurricane_beam: MeshInstance3D
var _hurricane_mat: StandardMaterial3D
var _wind_preview_beam: MeshInstance3D
var _wind_preview_mat: StandardMaterial3D
var _slide_guide_root: Node3D
var _slide_guide_line: MeshInstance3D
var _slide_guide_head: MeshInstance3D
var _slide_guide_mat: StandardMaterial3D
var _arc_beam: MeshInstance3D
var _arc_mat: StandardMaterial3D
var _cell_border_mats: Array[StandardMaterial3D] = []
var _blower_blades: Array[Node3D] = []
var _vacuum_rings: Array[Node3D] = []
var _capacitor_orbs: Array[Node3D] = []


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_build_dock_backdrop_and_rungs()
	_build_d48_silhouette_claw()
	_build_sliding_rooms()
	_build_empty_slot_indicator()
	_build_effect_beams()
	_build_hp_pips()
	_apply_cjk_system_font()

	if player != null:
		player.collision_mask = 1
		player.audio_chime = audio_chime
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_show_toast)
		player.chime_started.connect(_on_player_chime_started)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if boss != null:
		boss.audio_chime = audio_chime
		boss.set_player_ref(player)
		boss.set_hijack_allowed_checker(_can_boss_hijack_now)
		boss.set_hijack_target_callbacks(_pick_boss_hijack_room_id, _get_room_lock_global_pos)
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.wedge_toss_requested.connect(_spawn_steel_wedge)
		boss.hijack_slide_requested.connect(_on_boss_hijack_requested)
		boss.hijack_cancelled.connect(_on_boss_hijack_cancelled)
		boss.skid_wall_slam_occurred.connect(_on_boss_skid_wall_slam)
		boss.skid_entered_dock_zone.connect(_on_boss_skid_entered_dock)
		boss.boss_feedback.connect(_show_toast)
		boss.camera_shake_requested.connect(_on_camera_shake)
		boss.hitstop_requested.connect(_on_hitstop)
		boss.defeated_signal.connect(_on_boss_defeated)
		boss.wake_up()

	if escape_zone != null:
		escape_zone.body_entered.connect(_on_escape_entered)
		escape_zone.body_exited.connect(_on_escape_exited)

	if retry_button != null:
		retry_button.pressed.connect(reset_fight)

	if camera != null:
		camera.position = Vector3(0.0, 7.6, 28.5)
		camera.rotation = Vector3.ZERO
		camera.fov = 41.0

	_update_highlighted_room()
	_update_d48_claw_visual(0.016)
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("开场提示：先按 [Y] 挪开下高压电舱 → 打通鼓风×抽气风道轰 14 HP！", Color(1.0, 0.88, 0.34))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_toast_timer = maxf(0.0, _toast_timer - delta)
	if _toast_timer <= 0.0 and toast_label != null and toast_label.text != "":
		toast_label.text = ""

	# R 秒重打边沿检测
	var r_down: bool = Input.is_physical_key_pressed(KEY_R)
	if r_down and not _prev_retry_down:
		reset_fight()
		_prev_retry_down = r_down
		return
	_prev_retry_down = r_down

	# 拦截 LT/Q 强启邻舱满功率爆闪电焊定身 2.2s（先于子 EevoPlayer 运行，避免双扣）
	var holding_ult: bool = Input.is_action_pressed(&"ultimate")
	var just_ult: bool = (not _prev_ultimate_down) and (holding_ult or Input.is_action_just_pressed(&"ultimate"))
	_prev_ultimate_down = holding_ult
	if just_ult and player != null and player.overcharge_energy >= EevoPlayer.ULTIMATE_COST - 0.001 and not player.has_swallowed_projectile and player.current_state != EevoPlayer.MoveState.RESPAWN and not player.is_parry_whiff_locked():
		if trigger_lt_force_bay():
			_pending_restore_oc = maxf(0.0, player.overcharge_energy - EevoPlayer.ULTIMATE_COST)
			player.overcharge_energy = 0.0
			call_deferred("_restore_player_overcharge")

	# D-77 高位撤离门：仅站在高位门龛并持续按住 RT 0.6s 才退出
	if _player_in_escape_zone and Input.is_action_pressed(&"tether_magnet"):
		_escape_hold_timer += delta
		if _escape_hold_timer >= ESCAPE_HOLD_DURATION:
			_escape_to_hub()
			return
	else:
		_escape_hold_timer = 0.0

	# D-60 真时停时冻结舞台逻辑，确保 360° 瞄准绝对稳定
	if player != null and player.has_swallowed_projectile:
		_update_camera_shake(delta)
		return

	pressure_cooldown = maxf(0.0, pressure_cooldown - delta)
	arc_cooldown = maxf(0.0, arc_cooldown - delta)
	pressure_burst_active_timer = maxf(0.0, pressure_burst_active_timer - delta)
	empty_slot_red_lock_timer = maxf(0.0, empty_slot_red_lock_timer - delta)
	opening_demo_timer = maxf(0.0, opening_demo_timer - delta)

	_tick_p2_red_lock(delta)
	_tick_slide_state(delta)
	_check_d60_remote_lock_hits()
	_check_pressure_hurricane()
	_check_capacitor_arc()
	_tick_wedges(delta)
	_tick_fx_nodes(delta)
	_tick_room_animations(delta)
	_update_highlighted_room()
	_update_empty_slot_visual()
	_update_d48_claw_visual(delta)
	_update_beam_visuals()
	_update_camera_shake(delta)
	_refresh_boss_hud()


func _restore_player_overcharge() -> void:
	if _pending_restore_oc >= 0.0 and player != null:
		player.overcharge_energy = _pending_restore_oc
		_pending_restore_oc = -1.0
		_refresh_player_hud()


## ── 1. 单元格坐标工具（原点在每个 9×8 格的底部中央）──
static func cell_origin(col: int, row: int) -> Vector3:
	return Vector3(-CELL_W + float(col) * CELL_W, float(row) * CELL_H, 0.0)


func get_room_by_id(room_id: int) -> Dictionary:
	for r in rooms:
		if int(r["id"]) == room_id:
			return r
	return {}


func _set_room_field(room_id: int, key: String, val: Variant) -> void:
	for i in range(rooms.size()):
		if int(rooms[i]["id"]) == room_id:
			var d: Dictionary = rooms[i]
			d[key] = val
			rooms[i] = d
			return


func _get_room_at_cell(col: int, row: int) -> int:
	for r in rooms:
		if int(r["col"]) == col and int(r["row"]) == row:
			return int(r["id"])
	return -1


func is_room_adjacent_to_empty(room_id: int) -> bool:
	var r: Dictionary = get_room_by_id(room_id)
	if r.is_empty():
		return false
	var dc: int = abs(int(r["col"]) - empty_cell.x)
	var dr: int = abs(int(r["row"]) - empty_cell.y)
	return (dc + dr) == 1


func get_eligible_slide_room_ids() -> Array[int]:
	var out: Array[int] = []
	for r in rooms:
		var rid: int = int(r["id"])
		if is_room_adjacent_to_empty(rid):
			out.append(rid)
	return out


## ── 2. 构建 3×2 调配坞背景框架 + 两侧黄铜防软锁爬梯（0 蓝可达双层！）──
func _build_dock_backdrop_and_rungs() -> void:
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.14, 0.17, 0.22)
	frame_mat.metallic = 0.66
	frame_mat.roughness = 0.44

	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.86, 0.66, 0.24)
	rail_mat.metallic = 0.78
	rail_mat.roughness = 0.30

	# 3 列垂直滑轨分隔槽线（z = -2.2）
	for sx in [-4.5, 4.5]:
		var sep := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.32, 16.0, 0.4)
		sep.mesh = sm
		sep.position = Vector3(sx, 8.0, -2.2)
		sep.set_surface_override_material(0, frame_mat)
		dock_parts.add_child(sep)

	# 水平双轨滑梁（y = 0.1, 8.0, 15.9）
	for ry in [0.1, 8.0, 15.9]:
		var hbeam := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(27.0, 0.36, 0.5)
		hbeam.mesh = hm
		hbeam.position = Vector3(0.0, ry, -2.2)
		hbeam.set_surface_override_material(0, rail_mat)
		dock_parts.add_child(hbeam)

	# 两侧外缘黄铜爬梯踏板（0 蓝从 y=0 无痛爬至 y=8！首阶 2.45m 留出坦克 2.24m 通行净空！）
	var step_mesh := BoxMesh.new()
	step_mesh.size = Vector3(1.15, 0.22, 1.45)
	for side_x in [-12.8, 12.8]:
		for sy in [2.45, 4.35, 6.25, 8.0]:
			var st := WallSurface.new()
			st.surface_kind = WallSurface.SurfaceKind.SOLID
			st.position = Vector3(side_x, sy, 0.0)
			st.add_to_group(&"dock_brass_steps")
			dock_parts.add_child(st)
			var col := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(1.15, 0.22, 1.6)
			col.shape = bx
			st.add_child(col)
			var ms := MeshInstance3D.new()
			ms.mesh = step_mesh
			ms.set_surface_override_material(0, rail_mat)
			st.add_child(ms)


## ── 3. 背景巨型 D-48 剪影抓爪（物理上说明是外爪拉房，绝非主角手推钢墙！）──
func _build_d48_silhouette_claw() -> void:
	_d48_claw = Node3D.new()
	_d48_claw.name = "D48BackgroundClaw"
	_d48_claw.position = Vector3(0.0, 12.0, -3.15)
	dock_parts.add_child(_d48_claw)

	var sil_mat := StandardMaterial3D.new()
	sil_mat.albedo_color = Color(0.09, 0.12, 0.16)
	sil_mat.metallic = 0.65
	sil_mat.roughness = 0.55

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.95, 0.72, 0.18)
	trim_mat.emission_enabled = true
	trim_mat.emission = Color(0.96, 0.68, 0.14)
	trim_mat.emission_energy_multiplier = 0.65

	# 天车巨型悬臂
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(2.8, 14.0, 0.9)
	arm.mesh = am
	arm.position = Vector3(0.0, 7.2, 0.0)
	arm.set_surface_override_material(0, sil_mat)
	_d48_claw.add_child(arm)

	var hub := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(5.6, 1.35, 1.15)
	hub.mesh = hm
	hub.set_surface_override_material(0, sil_mat)
	_d48_claw.add_child(hub)

	var eye := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = 0.42
	em.height = 0.84
	eye.mesh = em
	eye.position = Vector3(0.0, 0.0, 0.62)
	eye.set_surface_override_material(0, trim_mat)
	_d48_claw.add_child(eye)

	var jaw_m := BoxMesh.new()
	jaw_m.size = Vector3(0.75, 4.4, 0.8)
	_d48_jaw_l = MeshInstance3D.new()
	_d48_jaw_l.mesh = jaw_m
	_d48_jaw_l.position = Vector3(-2.65, -2.0, 0.0)
	_d48_jaw_l.set_surface_override_material(0, sil_mat)
	_d48_claw.add_child(_d48_jaw_l)

	_d48_jaw_r = MeshInstance3D.new()
	_d48_jaw_r.mesh = jaw_m
	_d48_jaw_r.position = Vector3(2.65, -2.0, 0.0)
	_d48_jaw_r.set_surface_override_material(0, sil_mat)
	_d48_claw.add_child(_d48_jaw_r)

	var tag := Label3D.new()
	tag.text = "D-48 调配巨爪"
	tag.position = Vector3(0.0, 1.45, 0.72)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font = _sys_font
	tag.font_size = 28
	tag.pixel_size = 0.014
	tag.modulate = Color(0.95, 0.78, 0.34, 0.85)
	tag.outline_size = 5
	tag.outline_modulate = Color(0.03, 0.05, 0.08, 0.9)
	tag.add_to_group(&"cjk_label3d")
	_d48_claw.add_child(tag)


## ── 4. 构建 5 间可滑行舱室（零跨父级重挂，每间挂独立 Node3D 平滑移动）──
## ── 1b. D-85 / D-92 生态兼容接口（重力 & 真空模式）──
func set_chamber_gravity(g_ratio: float) -> void:
	chamber_gravity_ratio = clampf(g_ratio, 0.0, 2.5)
	if player != null:
		player.gravity_strength = BASE_GRAVITY * chamber_gravity_ratio
	if boss != null and boss.has_method("set_gravity_ratio"):
		boss.set_gravity_ratio(chamber_gravity_ratio)
	_refresh_boss_hud()


func set_vacuum_mode(vac: bool) -> void:
	chamber_in_vacuum = vac
	if player != null:
		player.set_in_vacuum(vac)
	_refresh_boss_hud()


func _build_sliding_rooms() -> void:
	rooms.clear()
	_cell_border_mats.clear()
	_blower_blades.clear()
	_vacuum_rings.clear()
	_capacitor_orbs.clear()

	for spec in INITIAL_ROOM_SPECS:
		var rid: int = int(spec["id"])
		var kind: StringName = spec["kind"]
		var label_txt: String = String(spec["label"])
		var col: int = int(spec["col"])
		var row: int = int(spec["row"])
		var accent: Color = spec["color"]

		var rnode := Node3D.new()
		rnode.name = "Room_%d_%s" % [rid, String(kind)]
		rnode.add_to_group(&"sliding_rooms")
		rnode.position = cell_origin(col, row)
		rooms_root.add_child(rnode)

		# 舱室背板（柔和半透明底色 + 科技边框）
		var bg_mat := StandardMaterial3D.new()
		var base_tint: Color = Color(0.11, 0.16, 0.22)
		if kind == &"blower":
			base_tint = Color(0.09, 0.20, 0.26)
		elif kind == &"vacuum":
			base_tint = Color(0.08, 0.14, 0.24)
		elif kind == &"capacitor":
			base_tint = Color(0.18, 0.11, 0.24) if rid == 2 else Color(0.22, 0.14, 0.11)
		elif kind == &"neutral":
			base_tint = Color(0.20, 0.22, 0.25)
		bg_mat.albedo_color = base_tint
		bg_mat.roughness = 0.72

		var bg := MeshInstance3D.new()
		var bgm := BoxMesh.new()
		bgm.size = Vector3(CELL_W - 0.16, CELL_H - 0.16, 0.36)
		bg.mesh = bgm
		bg.position = Vector3(0.0, CELL_H * 0.5, -1.75)
		bg.set_surface_override_material(0, bg_mat)
		rnode.add_child(bg)

		# 舱室结构墙（两侧留 4.4m 高门洞！顶部 3.6m 实体舱壁）
		var wall_mat := StandardMaterial3D.new()
		wall_mat.albedo_color = accent.darkened(0.55)
		wall_mat.metallic = 0.58
		wall_mat.roughness = 0.38

		var bulk_h: float = CELL_H - DOOR_HEIGHT # 3.6m
		var bulk_m := BoxMesh.new()
		bulk_m.size = Vector3(0.30, bulk_h, 2.6)
		for side_x in [-CELL_W * 0.5 + 0.15, CELL_W * 0.5 - 0.15]:
			var bulk := MeshInstance3D.new()
			bulk.mesh = bulk_m
			bulk.position = Vector3(side_x, DOOR_HEIGHT + bulk_h * 0.5, 0.0)
			bulk.set_surface_override_material(0, wall_mat)
			rnode.add_child(bulk)

		# 舱室底板（左右各 2.9m 实体，中央 3.2m 留可上下通行井口！第 0 行下面有外框 Floor 绝不掉落）
		var floor_m := BoxMesh.new()
		floor_m.size = Vector3(2.9, 0.36, 2.7)
		var floor_col := BoxShape3D.new()
		floor_col.size = Vector3(2.9, 0.36, 2.7)
		for seg_x in [-3.05, 3.05]:
			var fs := WallSurface.new()
			fs.surface_kind = WallSurface.SurfaceKind.SOLID
			fs.position = Vector3(seg_x, -0.18, 0.0)
			rnode.add_child(fs)
			var fc := CollisionShape3D.new()
			fc.shape = floor_col
			fs.add_child(fc)
			var fm := MeshInstance3D.new()
			fm.mesh = floor_m
			# 轻微抬后 z 偏移防与 Arena/Floor y=0 表面重叠闪烁（z-fighting）
			fm.position = Vector3(0.0, -0.02, 0.02)
			fm.set_surface_override_material(0, wall_mat)
			fs.add_child(fm)

		# 舱室顶部横梁装饰条
		var top_bar := MeshInstance3D.new()
		var tbm := BoxMesh.new()
		tbm.size = Vector3(CELL_W - 0.10, 0.28, 2.8)
		top_bar.mesh = tbm
		top_bar.position = Vector3(0.0, CELL_H - 0.14, 0.0)
		top_bar.set_surface_override_material(0, wall_mat)
		rnode.add_child(top_bar)

		# 舱室专属功能造型
		_decorate_room_by_kind(rnode, kind, accent)

		# 门牌 Label3D
		var lbl := Label3D.new()
		lbl.text = label_txt
		lbl.position = Vector3(0.0, CELL_H - 0.95, 0.65)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.font = _sys_font
		lbl.font_size = 28
		lbl.pixel_size = 0.011
		lbl.modulate = accent.lightened(0.25)
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.04, 0.06, 0.09, 0.95)
		lbl.add_to_group(&"cjk_label3d")
		rnode.add_child(lbl)

		# 滑轨锁（D-60 远射靶点 + 亮黄选中框！同一时刻仅 1 个房间高亮！）
		var lock_node := Node3D.new()
		lock_node.name = "RailLock_%d" % rid
		lock_node.position = Vector3(0.0, 6.1, 0.72)
		lock_node.add_to_group(&"rail_locks")
		rnode.add_child(lock_node)

		var lock_mat := StandardMaterial3D.new()
		lock_mat.albedo_color = Color(0.68, 0.56, 0.24)
		lock_mat.metallic = 0.8
		lock_mat.roughness = 0.3
		var lock_core := MeshInstance3D.new()
		var lcm := CylinderMesh.new()
		lcm.top_radius = 0.42
		lcm.bottom_radius = 0.42
		lcm.height = 0.24
		lock_core.mesh = lcm
		lock_core.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		lock_core.set_surface_override_material(0, lock_mat)
		lock_node.add_child(lock_core)

		var hl_mat := StandardMaterial3D.new()
		hl_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hl_mat.albedo_color = Color(1.0, 0.92, 0.20, 0.94)
		_cell_border_mats.append(hl_mat)

		var hl_root := Node3D.new()
		hl_root.name = "YellowTargetBox"
		hl_root.visible = false
		lock_node.add_child(hl_root)

		var hbar := BoxMesh.new()
		hbar.size = Vector3(2.05, 0.16, 0.12)
		for hy in [-0.75, 0.75]:
			var s := MeshInstance3D.new()
			s.mesh = hbar
			s.position = Vector3(0.0, hy, 0.18)
			s.set_surface_override_material(0, hl_mat)
			hl_root.add_child(s)
		var vbar := BoxMesh.new()
		vbar.size = Vector3(0.16, 1.66, 0.12)
		for hx in [-0.95, 0.95]:
			var s := MeshInstance3D.new()
			s.mesh = vbar
			s.position = Vector3(hx, 0.0, 0.18)
			s.set_surface_override_material(0, hl_mat)
			hl_root.add_child(s)

		var y_tag := Label3D.new()
		y_tag.text = "[Y] 滑房"
		y_tag.position = Vector3(0.0, -1.10, 0.25)
		y_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		y_tag.no_depth_test = true
		y_tag.font = _sys_font
		y_tag.font_size = 28
		y_tag.pixel_size = 0.011
		y_tag.modulate = Color(1.0, 0.94, 0.28)
		y_tag.outline_size = 6
		y_tag.outline_modulate = Color(0.04, 0.06, 0.09, 0.95)
		y_tag.add_to_group(&"cjk_label3d")
		hl_root.add_child(y_tag)

		rooms.append({
			"id": rid,
			"kind": kind,
			"label": label_txt,
			"col": col,
			"row": row,
			"node": rnode,
			"lock_node": lock_node,
			"highlight_root": hl_root,
			"lock_mat": lock_mat,
			"accent": accent,
			"last_step_delta": Vector3.ZERO,
		})


func _decorate_room_by_kind(rnode: Node3D, kind: StringName, accent: Color) -> void:
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = accent
	glow_mat.emission_enabled = true
	glow_mat.emission = accent
	glow_mat.emission_energy_multiplier = 1.65

	if kind == &"blower":
		# 青白鼓风机巨型旋翼（持续旋转，一眼看出这是鼓风推进舱！）
		var shroud := MeshInstance3D.new()
		var stm := TorusMesh.new()
		stm.inner_radius = 1.72
		stm.outer_radius = 2.02
		shroud.mesh = stm
		shroud.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		shroud.position = Vector3(0.0, 2.75, -1.20)
		shroud.set_surface_override_material(0, glow_mat)
		rnode.add_child(shroud)

		var fan_hub := Node3D.new()
		fan_hub.name = "BlowerBladeRotor"
		fan_hub.position = Vector3(0.0, 2.75, -1.16)
		rnode.add_child(fan_hub)
		var blade_m := BoxMesh.new()
		blade_m.size = Vector3(3.35, 0.42, 0.14)
		for bi in range(2):
			var bl := MeshInstance3D.new()
			bl.mesh = blade_m
			bl.rotation = Vector3(0.0, 0.0, float(bi) * PI * 0.5)
			bl.set_surface_override_material(0, glow_mat)
			fan_hub.add_child(bl)
		_blower_blades.append(fan_hub)
	elif kind == &"vacuum":
		# 抽气真空舱：内嵌黄铜爬梯 + 3 级实体防软锁踏板（0 蓝可无痛登顶！）
		var brass_mat := StandardMaterial3D.new()
		brass_mat.albedo_color = Color(0.92, 0.72, 0.26)
		brass_mat.metallic = 0.84
		brass_mat.roughness = 0.24

		for rx in [-0.72, 0.72]:
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(0.14, 7.6, 0.14)
			rail.mesh = rm
			rail.position = Vector3(rx, 3.9, -0.85)
			rail.set_surface_override_material(0, brass_mat)
			rnode.add_child(rail)

		var step_m := BoxMesh.new()
		step_m.size = Vector3(1.85, 0.20, 1.35)
		var step_col_s := BoxShape3D.new()
		step_col_s.size = Vector3(1.85, 0.20, 1.4)
		for sy in [2.45, 4.45, 6.45]:
			var step := WallSurface.new()
			step.name = "VacuumBrassStep_%d" % int(roundf(sy * 10.0))
			step.surface_kind = WallSurface.SurfaceKind.SOLID
			step.add_to_group(&"vacuum_brass_ladders")
			step.position = Vector3(0.0, sy, 0.0)
			rnode.add_child(step)
			var sc := CollisionShape3D.new()
			sc.shape = step_col_s
			step.add_child(sc)
			var sm := MeshInstance3D.new()
			sm.mesh = step_m
			sm.set_surface_override_material(0, brass_mat)
			step.add_child(sm)

		var vortex_pivot := Node3D.new()
		vortex_pivot.name = "VacuumVortex"
		vortex_pivot.position = Vector3(0.0, 3.0, -1.25)
		rnode.add_child(vortex_pivot)
		var core := MeshInstance3D.new()
		var cm := TorusMesh.new()
		cm.inner_radius = 1.15
		cm.outer_radius = 1.55
		core.mesh = cm
		core.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		core.set_surface_override_material(0, glow_mat)
		vortex_pivot.add_child(core)
		var inner_ring := MeshInstance3D.new()
		var irm := TorusMesh.new()
		irm.inner_radius = 0.55
		irm.outer_radius = 0.78
		inner_ring.mesh = irm
		inner_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		inner_ring.set_surface_override_material(0, glow_mat)
		vortex_pivot.add_child(inner_ring)
		_vacuum_rings.append(vortex_pivot)
	elif kind == &"capacitor":
		# 高压电舱双柱特斯拉线圈 + 脉冲放电球
		var coil_m := CylinderMesh.new()
		coil_m.top_radius = 0.36
		coil_m.bottom_radius = 0.48
		coil_m.height = 3.2
		var orb_m := SphereMesh.new()
		orb_m.radius = 0.34
		orb_m.height = 0.68
		for cx in [-2.35, 2.35]:
			var coil := MeshInstance3D.new()
			coil.mesh = coil_m
			coil.position = Vector3(cx, 2.2, -1.15)
			coil.set_surface_override_material(0, glow_mat)
			rnode.add_child(coil)
			var orb := MeshInstance3D.new()
			orb.mesh = orb_m
			orb.position = Vector3(cx, 4.05, -1.15)
			orb.set_surface_override_material(0, glow_mat)
			rnode.add_child(orb)
			_capacitor_orbs.append(orb)
	else:
		# 中立检修舱：简约瓷白十字检修标线
		var trim := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(3.4, 0.28, 0.16)
		trim.mesh = tm
		trim.position = Vector3(0.0, 2.6, -1.45)
		trim.set_surface_override_material(0, glow_mat)
		rnode.add_child(trim)
		var vtrim := MeshInstance3D.new()
		var vtm := BoxMesh.new()
		vtm.size = Vector3(0.28, 2.2, 0.16)
		vtrim.mesh = vtm
		vtrim.position = Vector3(0.0, 2.6, -1.45)
		vtrim.set_surface_override_material(0, glow_mat)
		rnode.add_child(vtrim)


func _build_empty_slot_indicator() -> void:
	_empty_warn_frame = Node3D.new()
	_empty_warn_frame.name = "EmptySlotWarnFrame"
	dock_parts.add_child(_empty_warn_frame)

	_empty_warn_mat = StandardMaterial3D.new()
	_empty_warn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_empty_warn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_empty_warn_mat.albedo_color = Color(1.0, 0.70, 0.14, 0.0)

	var hbar := BoxMesh.new()
	hbar.size = Vector3(CELL_W - 0.35, 0.22, 0.16)
	for hy in [0.22, CELL_H - 0.22]:
		var s := MeshInstance3D.new()
		s.mesh = hbar
		s.position = Vector3(0.0, hy, 0.65)
		s.set_surface_override_material(0, _empty_warn_mat)
		_empty_warn_frame.add_child(s)
	var vbar := BoxMesh.new()
	vbar.size = Vector3(0.22, CELL_H - 0.35, 0.16)
	for hx in [-CELL_W * 0.5 + 0.22, CELL_W * 0.5 - 0.22]:
		var s := MeshInstance3D.new()
		s.mesh = vbar
		s.position = Vector3(hx, CELL_H * 0.5, 0.65)
		s.set_surface_override_material(0, _empty_warn_mat)
		_empty_warn_frame.add_child(s)


func _build_effect_beams() -> void:
	_hurricane_mat = StandardMaterial3D.new()
	_hurricane_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hurricane_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hurricane_mat.albedo_color = Color(0.42, 0.96, 1.0, 0.0)
	_hurricane_beam = MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(1.0, 3.2, 1.4)
	_hurricane_beam.mesh = hm
	_hurricane_beam.set_surface_override_material(0, _hurricane_mat)
	_hurricane_beam.visible = false
	dock_parts.add_child(_hurricane_beam)

	# 鼓风机 × 抽气舱同排压差预告气流带（让玩家一眼看懂“风道就差中间挡着的房间！”）
	_wind_preview_mat = StandardMaterial3D.new()
	_wind_preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wind_preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wind_preview_mat.albedo_color = Color(0.38, 0.94, 1.0, 0.0)
	_wind_preview_beam = MeshInstance3D.new()
	var wpm := BoxMesh.new()
	wpm.size = Vector3(1.0, 0.34, 0.12)
	_wind_preview_beam.mesh = wpm
	_wind_preview_beam.set_surface_override_material(0, _wind_preview_mat)
	_wind_preview_beam.visible = false
	dock_parts.add_child(_wind_preview_beam)

	# 金色滑房箭头（指向：当前高亮房 → 空滑槽！）
	_slide_guide_root = Node3D.new()
	_slide_guide_root.name = "SlideGuideArrow"
	_slide_guide_root.visible = false
	dock_parts.add_child(_slide_guide_root)
	_slide_guide_mat = StandardMaterial3D.new()
	_slide_guide_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_slide_guide_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slide_guide_mat.albedo_color = Color(1.0, 0.92, 0.24, 0.88)
	_slide_guide_line = MeshInstance3D.new()
	var glm := BoxMesh.new()
	glm.size = Vector3(1.0, 0.18, 0.12)
	_slide_guide_line.mesh = glm
	_slide_guide_line.set_surface_override_material(0, _slide_guide_mat)
	_slide_guide_root.add_child(_slide_guide_line)
	_slide_guide_head = MeshInstance3D.new()
	var ghm := CylinderMesh.new()
	ghm.top_radius = 0.0
	ghm.bottom_radius = 0.45
	ghm.height = 0.92
	_slide_guide_head.mesh = ghm
	_slide_guide_head.rotation = Vector3(0.0, 0.0, -PI * 0.5)
	_slide_guide_head.set_surface_override_material(0, _slide_guide_mat)
	_slide_guide_root.add_child(_slide_guide_head)

	_arc_mat = StandardMaterial3D.new()
	_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_arc_mat.albedo_color = Color(0.90, 0.54, 1.0, 0.0)
	_arc_beam = MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(1.0, 0.85, 0.85)
	_arc_beam.mesh = am
	_arc_beam.set_surface_override_material(0, _arc_mat)
	_arc_beam.visible = false
	dock_parts.add_child(_arc_beam)


## ── 5. 单键滑房状态机（0.30s 琥珀预警 → 0.38s 平滑移位 + 0.15s 防夹护栏！）──
func _on_player_chime_started() -> void:
	# D-85 / D-13：真空中须脚踩钢板/踏板骨传导才能敲响滑轨锁
	if chamber_in_vacuum and player != null and not player.is_on_floor():
		vacuum_chime_blocked_count += 1
		_show_toast("真空无空气传声！落回地面/黄铜梯再按 [Y] 骨导移房！", Color(0.46, 0.86, 1.0))
		return
	# 趁 Boss 劫持前摇抢先按 Y 移房，也可打断劫持！
	if boss != null and boss.state == BossSlidingBay.BossState.HIJACK_WINDUP:
		boss.interrupt_hijack()
	request_y_slide()


func request_y_slide() -> bool:
	_update_highlighted_room()
	if highlighted_room_id < 0:
		return false
	return start_room_slide(highlighted_room_id, &"player_y")


func start_room_slide(room_id: int, source: StringName = &"player_y") -> bool:
	if slide_state != SlideState.IDLE:
		return false
	if empty_slot_red_lock_timer > 0.0:
		if source == &"player_y":
			_show_toast("空滑槽红锁中（剩余 %.1fs）！" % empty_slot_red_lock_timer, Color(1.0, 0.34, 0.24))
		return false
	if not is_room_adjacent_to_empty(room_id):
		return false

	var r: Dictionary = get_room_by_id(room_id)
	if r.is_empty():
		return false

	sliding_room_id = room_id
	slide_from_cell = Vector2i(int(r["col"]), int(r["row"]))
	slide_to_cell = empty_cell
	slide_state = SlideState.WARN
	slide_timer = SLIDE_WARN_DURATION
	anti_pinch_timer = 0.0

	if source == &"player_y":
		y_slides_count += 1
	elif source == &"d60_remote":
		d60_remote_slides += 1
	elif source == &"boss_hijack":
		boss_hijack_slides += 1

	if audio_chime != null:
		audio_chime.play_flipper_snap()
	_show_toast("琥珀预警 0.3s！D-48 巨爪即将拖动 [%s]！" % String(r["label"]), Color(1.0, 0.80, 0.24))
	return true


func _tick_slide_state(delta: float) -> void:
	anti_pinch_timer = maxf(0.0, anti_pinch_timer - delta)
	for i in range(rooms.size()):
		var d: Dictionary = rooms[i]
		d["last_step_delta"] = Vector3.ZERO
		rooms[i] = d

	if slide_state == SlideState.IDLE:
		return

	slide_timer -= delta
	var r: Dictionary = get_room_by_id(sliding_room_id)
	if r.is_empty():
		slide_state = SlideState.IDLE
		sliding_room_id = -1
		return

	if slide_state == SlideState.WARN:
		if slide_timer <= 0.0:
			slide_state = SlideState.SLIDING
			slide_timer = SLIDE_MOVE_DURATION
			anti_pinch_timer = ANTI_PINCH_PUSH_DURATION
			_apply_anti_pinch_guard(r)
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
		return

	if slide_state == SlideState.SLIDING:
		var t: float = clampf(1.0 - slide_timer / SLIDE_MOVE_DURATION, 0.0, 1.0)
		var smooth_t: float = t * t * (3.0 - 2.0 * t)
		var p_from: Vector3 = cell_origin(slide_from_cell.x, slide_from_cell.y)
		var p_to: Vector3 = cell_origin(slide_to_cell.x, slide_to_cell.y)
		var rnode := r["node"] as Node3D
		var prev_pos: Vector3 = rnode.position
		var next_pos: Vector3 = p_from.lerp(p_to, smooth_t)
		rnode.position = next_pos
		var step_delta: Vector3 = next_pos - prev_pos
		_set_room_field(sliding_room_id, "last_step_delta", step_delta)
		_sync_actors_with_room(prev_pos, step_delta, slide_from_cell.y)
		_apply_anti_pinch_guard(r)

		if t >= 1.0:
			rnode.position = p_to
			_set_room_field(sliding_room_id, "col", slide_to_cell.x)
			_set_room_field(sliding_room_id, "row", slide_to_cell.y)
			empty_cell = slide_from_cell
			last_slid_room_id = sliding_room_id
			last_slid_fresh = true
			slides_completed += 1
			sliding_room_id = -1
			slide_state = SlideState.IDLE
			if audio_chime != null:
				audio_chime.play_iron_clang()
			_on_camera_shake(0.14, 0.10)


## 严格零跨父级重挂：同步位于当前滑行舱室内的玩家与 Boss 位置！
## - 保护固定在外框边缘（|x| >= 12.10）的黄铜爬梯玩家不被横拉摔落
## - 底部舱室向上抬升时，如升降梯般稳稳托起踩在左右底板段上的玩家！
func _sync_actors_with_room(room_prev_origin: Vector3, step_delta: Vector3, room_row: int) -> void:
	if step_delta.length_squared() < 0.000001:
		return
	var min_x: float = room_prev_origin.x - CELL_W * 0.5 + 0.1
	var max_x: float = room_prev_origin.x + CELL_W * 0.5 - 0.1
	var min_y: float = room_prev_origin.y
	var max_y: float = room_prev_origin.y + CELL_H

	if player != null and is_instance_valid(player):
		var px: float = player.global_position.x
		var py: float = player.global_position.y
		var on_outer_ladder: bool = absf(px) >= OUTER_LADDER_SAFE_X
		var in_room: bool = (px >= min_x and px <= max_x and py >= min_y and py <= max_y)
		if in_room and not on_outer_ladder:
			var is_vertical: bool = absf(step_delta.y) >= 0.001
			if not is_vertical:
				# 水平滑房：二层全跟；底层仅在站在本房高度内水平带走（防跳过门头被莫名拉扯）
				if room_row == 1 or py <= min_y + 2.4:
					player.global_position.x = clampf(px + step_delta.x, DOCK_MIN_X + 0.65, DOCK_MAX_X - 0.65)
			elif room_row == 1:
				# 二层往下落：完整跟随降落
				player.global_position.y = clampf(py + step_delta.y, 0.0, DOCK_MAX_Y - 1.2)
			elif absf(px - room_prev_origin.x) >= 1.55 and py >= min_y - 0.25 and py <= min_y + 1.65:
				# 底层往上抬且玩家脚踩左右底板段（避开中央升降井口）：按目标底板面稳稳托起如升降梯，避免 floor_snap 拉回底层！
				var target_py: float = clampf(room_prev_origin.y + step_delta.y + 0.63, 0.0, DOCK_MAX_Y - 1.2)
				if player.global_position.y < target_py:
					player.global_position.y = target_py
				if chamber_gravity_ratio > 0.05:
					player.velocity.y = maxf(player.velocity.y, 1.5)
				else:
					player.velocity.y = maxf(player.velocity.y, 0.0)
				player.floor_snap_length = 0.0

	if boss != null and is_instance_valid(boss) and not boss.is_defeated:
		var bx: float = boss.global_position.x
		var by: float = boss.global_position.y
		var b_in_room: bool = (bx >= min_x and bx <= max_x and by >= min_y and by <= max_y)
		if b_in_room and room_row == 0 and absf(step_delta.y) < 0.001:
			boss.global_position.x = clampf(bx + step_delta.x, BossSlidingBay.ARENA_MIN_X, BossSlidingBay.ARENA_MAX_X)


## 防夹弹开护栏：杜绝滑房门框夹死或穿模！
func _apply_anti_pinch_guard(r: Dictionary) -> void:
	var rnode := r["node"] as Node3D
	var center_x: float = rnode.position.x
	var base_y: float = rnode.position.y
	var seam_offsets: Array[float] = [-CELL_W * 0.5, CELL_W * 0.5]

	if player != null and is_instance_valid(player):
		# 位于外框固定黄铜爬梯（|x| >= 12.10）时跳过防夹横推，防把梯上玩家误拉进房间！
		if absf(player.global_position.x) >= OUTER_LADDER_SAFE_X:
			return
		var py: float = player.global_position.y
		if py >= base_y + DOOR_HEIGHT - 0.5 and py <= base_y + CELL_H:
			for off in seam_offsets:
				var sx: float = center_x + off
				if absf(player.global_position.x - sx) < 0.85:
					var push_dir: float = -signf(off)
					player.global_position.x = clampf(sx + push_dir * 1.15, DOCK_MIN_X + 0.65, DOCK_MAX_X - 0.65)
					anti_pinch_pushes += 1


## ── 6. 唯一亮黄目标滑轨锁挑选（自动按面向 + 最近距离挑 1 个！）──
func _update_highlighted_room() -> void:
	var eligible: Array[int] = get_eligible_slide_room_ids()
	var best_id: int = -1
	var best_score: float = INF

	var p_pos := Vector2(PLAYER_START_POS.x, PLAYER_START_POS.y)
	var p_face: float = 1.0
	if player != null and is_instance_valid(player):
		p_pos = Vector2(player.global_position.x, player.global_position.y)
		p_face = player.facing if absf(player.facing) > 0.1 else 1.0

	for rid in eligible:
		var r: Dictionary = get_room_by_id(rid)
		var lnode := r["lock_node"] as Node3D
		var lp := Vector2(lnode.global_position.x, lnode.global_position.y)
		var dist: float = p_pos.distance_to(lp)
		var facing_bonus: float = -3.8 if (lp.x - p_pos.x) * p_face >= -0.4 else 0.0
		var score: float = dist + facing_bonus
		if score < best_score:
			best_score = score
			best_id = rid

	highlighted_room_id = best_id
	var can_slide_now: bool = (slide_state == SlideState.IDLE and empty_slot_red_lock_timer <= 0.0)
	for r in rooms:
		var rid: int = int(r["id"])
		var hl := r["highlight_root"] as Node3D
		var lnode := r["lock_node"] as Node3D
		var lmat := r["lock_mat"] as StandardMaterial3D
		var is_eligible: bool = eligible.has(rid) and can_slide_now
		var is_hl: bool = (rid == highlighted_room_id and can_slide_now)
		hl.visible = is_hl
		# 仅给可滑相邻滑轨锁挂 swallow_targets 组，方便 D-60 时停微吸，无输入仍优先锁 Boss！
		if is_eligible:
			if not lnode.is_in_group(&"swallow_targets"):
				lnode.add_to_group(&"swallow_targets")
		else:
			if lnode.is_in_group(&"swallow_targets"):
				lnode.remove_from_group(&"swallow_targets")
		if lmat != null:
			if is_hl:
				lmat.albedo_color = Color(1.0, 0.90, 0.24)
				lmat.emission_enabled = true
				lmat.emission = Color(1.0, 0.84, 0.18)
				lmat.emission_energy_multiplier = 2.0
			elif is_eligible:
				lmat.albedo_color = Color(0.86, 0.72, 0.26)
				lmat.emission_enabled = true
				lmat.emission = Color(0.76, 0.62, 0.18)
				lmat.emission_energy_multiplier = 0.65
			else:
				lmat.albedo_color = Color(0.55, 0.46, 0.22)
				lmat.emission_enabled = false

	# 更新「高亮房 → 空滑槽」金色导向箭头！
	if _slide_guide_root != null:
		var show_arrow: bool = can_slide_now and highlighted_room_id >= 0
		_slide_guide_root.visible = show_arrow
		if show_arrow:
			var hr: Dictionary = get_room_by_id(highlighted_room_id)
			var src_p: Vector3 = (hr["node"] as Node3D).position + Vector3(0.0, CELL_H * 0.56, 0.78)
			var dst_p: Vector3 = cell_origin(empty_cell.x, empty_cell.y) + Vector3(0.0, CELL_H * 0.56, 0.78)
			var diff: Vector3 = dst_p - src_p
			var dist: float = diff.length()
			var dir: Vector3 = diff / maxf(0.01, dist)
			var start_p: Vector3 = src_p + dir * 2.15
			var end_p: Vector3 = dst_p - dir * 1.45
			var span: Vector3 = end_p - start_p
			var ang: float = atan2(dir.y, dir.x)
			_slide_guide_line.position = (start_p + end_p) * 0.5
			_slide_guide_line.scale = Vector3(maxf(0.6, span.length()), 1.0, 1.0)
			_slide_guide_line.rotation = Vector3(0.0, 0.0, ang)
			var pulse_off: float = 0.22 * sin(_anim_time * (14.0 if opening_demo_timer > 0.0 else 7.0))
			_slide_guide_head.position = end_p + dir * pulse_off
			_slide_guide_head.rotation = Vector3(0.0, 0.0, ang - PI * 0.5)
			_slide_guide_mat.albedo_color.a = 0.65 + 0.30 * absf(sin(_anim_time * 8.0))


## ── 7. D-60 远射滑轨锁遥控滑房 ──
func _check_d60_remote_lock_hits() -> void:
	if slide_state != SlideState.IDLE or empty_slot_red_lock_timer > 0.0:
		return
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if not (node is EnemyProjectile) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var proj := node as EnemyProjectile
		if not proj.is_player_reflected or proj.hit_source != &"swallow_shot":
			continue
		for rid in get_eligible_slide_room_ids():
			var r: Dictionary = get_room_by_id(rid)
			var lnode := r["lock_node"] as Node3D
			var dist: float = Vector2(proj.global_position.x - lnode.global_position.x, proj.global_position.y - lnode.global_position.y).length()
			if dist <= D60_REMOTE_LOCK_RADIUS:
				start_room_slide(rid, &"d60_remote")
				_spawn_spark_burst(lnode.global_position, 10, Color(0.42, 0.98, 1.0))
				proj.queue_free()
				return


## ── 8. 风电双态连套结算（飓风 14 HP → 重甲免风 → 电容电弧 12 HP = 26 HP！）──
func _check_pressure_hurricane() -> void:
	if boss == null or boss.is_defeated or slide_state != SlideState.IDLE:
		return
	if pressure_cooldown > 0.0:
		return
	var r_blow: Dictionary = get_room_by_id(0)
	var r_vac: Dictionary = get_room_by_id(1)
	if r_blow.is_empty() or r_vac.is_empty():
		return
	if int(r_blow["row"]) != int(r_vac["row"]):
		return

	var col_b: int = int(r_blow["col"])
	var col_v: int = int(r_vac["col"])
	var lo: int = mini(col_b, col_v)
	var hi: int = maxi(col_b, col_v)
	# 同排相邻 OR 中间仅隔空滑槽（无隔挡舱室）即形成「压差飓风」走廊！
	for c in range(lo + 1, hi):
		if _get_room_at_cell(c, int(r_blow["row"])) != -1:
			return

	var row_idx: int = int(r_blow["row"])
	if boss.get_grid_row() != row_idx:
		return
	var b_col: int = boss.get_grid_col()
	if b_col < lo or b_col > hi:
		return

	var wind_dir: float = 1.0 if col_v > col_b else -1.0
	var p_lo: Vector3 = cell_origin(lo, row_idx)
	var p_hi: Vector3 = cell_origin(hi, row_idx)
	_hurricane_beam.position = Vector3((p_lo.x + p_hi.x) * 0.5, float(row_idx) * CELL_H + 2.2, 0.35)
	_hurricane_beam.scale = Vector3((p_hi.x - p_lo.x) + CELL_W * 0.65, 1.0, 1.0)
	pressure_burst_active_timer = 0.72
	pressure_cooldown = PRESSURE_COOLDOWN

	var res: Dictionary = boss.apply_hurricane_blast(wind_dir)
	if bool(res.get("hit", false)):
		hurricanes_fired += 1
		last_chain_damage = int(res.get("damage", 0))
		_last_hurricane_time = _anim_time
		_spawn_spark_burst(boss.get_hit_center(), 16, Color(0.42, 0.98, 1.0))
	elif bool(res.get("immune", false)):
		_spawn_spark_burst(boss.get_hit_center(), 10, Color(0.56, 0.80, 1.0))


func _check_capacitor_arc() -> void:
	if boss == null or boss.is_defeated or slide_state != SlideState.IDLE:
		return
	if arc_cooldown > 0.0 or not boss.heavy_armor:
		return
	var boss_c: int = boss.get_grid_col()
	var boss_r: int = boss.get_grid_row()
	for r in rooms:
		if r["kind"] != &"capacitor":
			continue
		var rid: int = int(r["id"])
		var dc: int = abs(int(r["col"]) - boss_c)
		var dr: int = abs(int(r["row"]) - boss_r)
		var same_row_adj: bool = (dr == 0 and dc <= 1)
		var slid_vert_adj: bool = (dc == 0 and dr == 1 and last_slid_fresh and last_slid_room_id == rid)
		if same_row_adj or slid_vert_adj:
			last_slid_fresh = false
			arc_cooldown = ARC_COOLDOWN
			var rnode := r["node"] as Node3D
			_fire_arc_beam_between(rnode.position + Vector3(0.0, 2.4, 0.5), boss.get_hit_center())
			var res: Dictionary = boss.apply_capacitor_arc(false, 2.4)
			if bool(res.get("shattered", false)):
				arc_shatters_fired += 1
				var dmg: int = int(res.get("damage", 0))
				if _anim_time - _last_hurricane_time <= 10.0:
					combo_chain_count += 1
					last_chain_damage = BossSlidingBay.HURRICANE_DAMAGE + dmg
				else:
					last_chain_damage = dmg
				_spawn_spark_burst(boss.get_hit_center(), 18, Color(0.90, 0.52, 1.0))
			return


## ── 9. LT 强启邻舱满功率爆闪电焊（2.2s 僵直！）──
func trigger_lt_force_bay() -> bool:
	if boss == null or boss.is_defeated:
		return false
	# 寻找距离 Boss 最近的舱室作为强启电焊源
	var best_room: Dictionary = {}
	var best_dist: float = INF
	for r in rooms:
		var rnode := r["node"] as Node3D
		var center := rnode.position + Vector3(0.0, 2.4, 0.0)
		var d: float = center.distance_to(boss.get_hit_center())
		if d < best_dist:
			best_dist = d
			best_room = r
	if best_room.is_empty():
		return false

	lt_welds_triggered += 1
	var src_pos: Vector3 = (best_room["node"] as Node3D).position + Vector3(0.0, 2.4, 0.6)
	_fire_arc_beam_between(src_pos, boss.get_hit_center(), Color(0.42, 0.98, 1.0, 0.95))
	var res: Dictionary = boss.apply_capacitor_arc(true, LT_WELD_STUN_DUR)
	if not bool(res.get("shattered", false)):
		boss.apply_lt_weld_stun(LT_WELD_STUN_DUR)
	_spawn_spark_burst(boss.get_hit_center(), 16, Color(0.46, 0.98, 1.0))
	return true


## ── 10. Boss 主动劫持滑房 & P2 3.0s 红锁空槽 ──
func _can_boss_hijack_now() -> bool:
	return slide_state == SlideState.IDLE and empty_slot_red_lock_timer <= 0.0 and pressure_burst_active_timer <= 0.0


func _pick_boss_hijack_room_id() -> int:
	if not _can_boss_hijack_now():
		return -1
	var eligible: Array[int] = get_eligible_slide_room_ids()
	if eligible.is_empty():
		return -1
	# 智能劫持：重甲态优先推走电舱，否则优先打乱鼓风/抽气舱！
	var target_id: int = eligible[0]
	for rid in eligible:
		var r: Dictionary = get_room_by_id(rid)
		if boss != null and boss.heavy_armor and r["kind"] == &"capacitor":
			return rid
		if r["kind"] == &"blower" or r["kind"] == &"vacuum":
			target_id = rid
	return target_id


func _get_room_lock_global_pos(room_id: int) -> Vector3:
	var r: Dictionary = get_room_by_id(room_id)
	if r.is_empty():
		return Vector3(0.0, 8.0, 0.0)
	return (r["lock_node"] as Node3D).global_position


func _on_boss_hijack_requested(target_room_id: int = -1) -> void:
	if not _can_boss_hijack_now():
		return
	var rid: int = target_room_id
	if rid < 0 or not is_room_adjacent_to_empty(rid):
		rid = _pick_boss_hijack_room_id()
	if rid >= 0:
		start_room_slide(rid, &"boss_hijack")


func _on_boss_hijack_cancelled() -> void:
	hijacks_cancelled_by_player += 1
	if player != null and is_instance_valid(player):
		player.normal_energy = minf(player.max_normal_energy, player.normal_energy + HIJACK_CANCEL_ENERGY)
		_refresh_player_hud()
	if boss != null:
		_spawn_spark_burst(boss.get_hit_center(), 12, Color(1.0, 0.90, 0.28))


func _on_boss_skid_entered_dock() -> void:
	# B+LB 打滑失控进入舱区时立刻清零风/电冷却，让玩家借弹反顺畅触发连套！
	pressure_cooldown = 0.0
	arc_cooldown = 0.0


func _on_boss_skid_wall_slam(wall_x: float, _bonus_dmg: int) -> void:
	_spawn_spark_burst(Vector3(wall_x, 1.35, 0.6), 18, Color(1.0, 0.78, 0.22))


func _tick_p2_red_lock(delta: float) -> void:
	if boss == null or boss.is_defeated or boss.phase < 2:
		return
	if slide_state != SlideState.IDLE or pressure_burst_active_timer > 0.0:
		return
	if empty_slot_red_lock_timer > 0.0:
		return
	_p2_lock_cd -= delta
	if _p2_lock_cd <= 0.0:
		_p2_lock_cd = P2_EMPTY_RED_LOCK_INTERVAL
		empty_slot_red_lock_timer = P2_EMPTY_RED_LOCK_DURATION
		red_locks_triggered += 1
		if audio_chime != null:
			audio_chime.play_guard_break_clack()
		_show_toast("P2 警报！空滑槽红锁 3.0s（暂不可移房）！", Color(1.0, 0.30, 0.22))


## ── 11. 可破坏门口钢楔（真实实体障碍！X/J 一鞭、B 黑铁球、D-60 反吐均可劈碎并回 +20 蓝！）──
func _spawn_steel_wedge(target_x: float, row_y: float) -> void:
	while _wedges.size() >= MAX_WEDGES:
		var old_w: Dictionary = _wedges.pop_front()
		var onode: Node = old_w.get("node")
		if is_instance_valid(onode):
			onode.queue_free()

	var wn := StaticBody3D.new()
	wn.name = "SteelDoorWedge"
	wn.add_to_group(&"door_wedges")
	wn.position = Vector3(target_x, row_y, 0.0)
	dock_parts.add_child(wn)

	var col := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.08, 1.18, 1.8)
	col.shape = bx
	col.position = Vector3(0.0, 0.59, 0.0)
	wn.add_child(col)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.56, 0.16)
	mat.metallic = 0.75
	mat.roughness = 0.30
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.44, 0.08)
	mat.emission_energy_multiplier = 0.55

	var mesh_n := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.08
	pm.bottom_radius = 0.68
	pm.height = 1.25
	pm.radial_segments = 4
	mesh_n.mesh = pm
	mesh_n.position = Vector3(0.0, 0.62, 0.0)
	mesh_n.set_surface_override_material(0, mat)
	wn.add_child(mesh_n)

	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stripe_mat.albedo_color = Color(1.0, 0.88, 0.24)
	var stripe := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(1.04, 0.12, 0.85)
	stripe.mesh = sm
	stripe.position = Vector3(0.0, 0.32, 0.05)
	stripe.set_surface_override_material(0, stripe_mat)
	wn.add_child(stripe)

	_wedges.append({"node": wn, "x": target_x, "y": row_y})


func _tick_wedges(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var whip_active: bool = Input.is_action_just_pressed(&"attack") and not player.is_parry_whiff_locked()
	var iron_ram: bool = (player.current_state == EevoPlayer.MoveState.IRON_BALL or player.current_state == EevoPlayer.MoveState.IRON_JET) and player.velocity.length() >= 7.0
	var i: int = _wedges.size() - 1
	while i >= 0:
		var w: Dictionary = _wedges[i]
		var wn := w["node"] as Node3D
		if not is_instance_valid(wn):
			_wedges.remove_at(i)
			i -= 1
			continue
		var wx: float = float(w["x"])
		var wy: float = float(w["y"])
		var dx: float = absf(player.global_position.x - wx)
		var dy: float = absf(player.global_position.y - (wy + 0.6))
		var hit_by_proj: bool = false
		for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
			if not (node is EnemyProjectile) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			var proj := node as EnemyProjectile
			if proj.is_player_reflected and absf(proj.global_position.x - wx) <= 0.95 and absf(proj.global_position.y - (wy + 0.6)) <= 1.15:
				hit_by_proj = true
				proj.queue_free()
				break
		if (whip_active and dx <= 3.1 and dy <= 1.8) or (iron_ram and dx <= 1.25 and dy <= 1.2) or hit_by_proj:
			_destroy_wedge_at(i)
		i -= 1


func _destroy_wedge_at(idx: int) -> void:
	var w: Dictionary = _wedges[idx]
	var wn := w["node"] as Node3D
	if is_instance_valid(wn):
		_spawn_spark_burst(wn.position + Vector3(0.0, 0.6, 0.3), 10, Color(1.0, 0.72, 0.24))
		wn.queue_free()
	_wedges.remove_at(idx)
	wedges_destroyed += 1
	if player != null and is_instance_valid(player):
		player.normal_energy = minf(player.max_normal_energy, player.normal_energy + WEDGE_SHATTER_ENERGY)
		_refresh_player_hud()
	if audio_chime != null:
		audio_chime.play_brittle_shatter()
	_on_hitstop(0.03)
	_show_toast("劈碎封门钢楔！+20 能量", Color(1.0, 0.88, 0.34))


## ── 12. 视觉更新（D-48 巨爪跟随、空槽警告框、风电光束、火星 VFX）──
func _update_empty_slot_visual() -> void:
	if _empty_warn_frame == null or _empty_warn_mat == null:
		return
	_empty_warn_frame.position = cell_origin(empty_cell.x, empty_cell.y)
	if empty_slot_red_lock_timer > 0.0:
		var p: float = 0.55 + 0.40 * sin(_anim_time * 18.0)
		_empty_warn_mat.albedo_color = Color(1.0, 0.16, 0.14, p)
	elif slide_state == SlideState.WARN:
		var p2: float = 0.60 + 0.35 * sin(_anim_time * 24.0)
		_empty_warn_mat.albedo_color = Color(1.0, 0.76, 0.16, p2)
	else:
		_empty_warn_mat.albedo_color = Color(0.95, 0.80, 0.36, 0.20)


func _update_d48_claw_visual(delta: float) -> void:
	if _d48_claw == null:
		return
	var target_pos: Vector3 = cell_origin(empty_cell.x, empty_cell.y) + Vector3(0.0, CELL_H + 1.2, -3.15)
	var grip_closed: bool = false
	if slide_state != SlideState.IDLE and sliding_room_id >= 0:
		var r: Dictionary = get_room_by_id(sliding_room_id)
		if not r.is_empty():
			var rnode := r["node"] as Node3D
			target_pos = rnode.position + Vector3(0.0, CELL_H + 0.6, -3.15)
			grip_closed = true
	_d48_claw.position = _d48_claw.position.lerp(target_pos, minf(1.0, delta * 14.0))
	var jaw_x: float = 2.05 if grip_closed else 2.85
	_d48_jaw_l.position.x = lerpf(_d48_jaw_l.position.x, -jaw_x, minf(1.0, delta * 16.0))
	_d48_jaw_r.position.x = lerpf(_d48_jaw_r.position.x, jaw_x, minf(1.0, delta * 16.0))


func _fire_arc_beam_between(a: Vector3, b: Vector3, tint: Color = Color(0.92, 0.54, 1.0, 0.95)) -> void:
	if _arc_beam == null or _arc_mat == null:
		return
	var mid: Vector3 = (a + b) * 0.5
	var diff: Vector3 = b - a
	var length: float = maxf(0.5, diff.length())
	_arc_beam.position = mid
	_arc_beam.scale = Vector3(length, 1.0, 1.0)
	_arc_beam.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))
	_arc_beam.visible = true
	_arc_mat.albedo_color = tint
	var tw := create_tween()
	tw.tween_property(_arc_mat, "albedo_color:a", 0.0, 0.42)
	tw.chain().tween_callback(func(): _arc_beam.visible = false)


func _tick_room_animations(delta: float) -> void:
	for rotor in _blower_blades:
		if is_instance_valid(rotor):
			rotor.rotation.z -= delta * 6.5
	for ring in _vacuum_rings:
		if is_instance_valid(ring):
			ring.rotation.z += delta * 2.2
			var s: float = 0.92 + 0.08 * sin(_anim_time * 7.5)
			ring.scale = Vector3(s, s, 1.0)
	var amp_cap: float = 1.24 if (boss != null and boss.heavy_armor and not boss.is_defeated) else 1.0
	for i in range(_capacitor_orbs.size()):
		var orb := _capacitor_orbs[i]
		if is_instance_valid(orb):
			var ps: float = amp_cap * (0.90 + 0.16 * sin(_anim_time * 12.0 + float(i)))
			orb.scale = Vector3.ONE * ps


func _update_beam_visuals() -> void:
	if _hurricane_beam != null and _hurricane_mat != null:
		var active: bool = pressure_burst_active_timer > 0.0
		_hurricane_beam.visible = active
		if active:
			_hurricane_mat.albedo_color.a = clampf(pressure_burst_active_timer / 0.72, 0.0, 1.0) * 0.62

	# 鼓风机 × 抽气舱同排时的压差走廊预告光带（挡住 1 间时淡青闪烁；畅通时高亮）
	if _wind_preview_beam != null and _wind_preview_mat != null:
		var rb: Dictionary = get_room_by_id(0)
		var rv: Dictionary = get_room_by_id(1)
		var show_preview: bool = (
			not rb.is_empty() and not rv.is_empty()
			and int(rb["row"]) == int(rv["row"])
			and (boss == null or not boss.is_defeated)
		)
		_wind_preview_beam.visible = show_preview and pressure_burst_active_timer <= 0.0
		if _wind_preview_beam.visible:
			var row_idx: int = int(rb["row"])
			var lo: int = mini(int(rb["col"]), int(rv["col"]))
			var hi: int = maxi(int(rb["col"]), int(rv["col"]))
			var blocked: bool = false
			for c in range(lo + 1, hi):
				if _get_room_at_cell(c, row_idx) != -1:
					blocked = true
					break
			var p_lo: Vector3 = cell_origin(lo, row_idx)
			var p_hi: Vector3 = cell_origin(hi, row_idx)
			_wind_preview_beam.position = Vector3((p_lo.x + p_hi.x) * 0.5, float(row_idx) * CELL_H + 2.65, 0.55)
			_wind_preview_beam.scale = Vector3((p_hi.x - p_lo.x) + CELL_W * 0.35, 1.0, 1.0)
			if blocked:
				var demo_boost: float = 0.25 if opening_demo_timer > 0.0 else 0.0
				_wind_preview_mat.albedo_color = Color(0.36, 0.90, 1.0, 0.16 + demo_boost + 0.12 * sin(_anim_time * 9.0))
			elif boss != null and boss.heavy_armor:
				_wind_preview_mat.albedo_color = Color(0.56, 0.72, 0.92, 0.18)
			else:
				_wind_preview_mat.albedo_color = Color(0.42, 0.98, 1.0, 0.42 + 0.20 * sin(_anim_time * 14.0))


func _spawn_spark_burst(origin: Vector3, count: int, color: Color) -> void:
	var sm := BoxMesh.new()
	sm.size = Vector3(0.18, 0.18, 0.18)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	for _i in range(count):
		var sp := MeshInstance3D.new()
		sp.mesh = sm
		sp.set_surface_override_material(0, mat)
		sp.position = origin + Vector3(0.0, 0.0, 0.6)
		dock_parts.add_child(sp)
		var ang: float = randf() * TAU
		var spd: float = randf_range(3.5, 9.5)
		_fx_nodes.append({
			"node": sp,
			"vel": Vector3(cos(ang) * spd, sin(ang) * spd, 0.0),
			"life": randf_range(0.28, 0.52),
		})


func _tick_fx_nodes(delta: float) -> void:
	var i: int = _fx_nodes.size() - 1
	while i >= 0:
		var fx: Dictionary = _fx_nodes[i]
		var n := fx["node"] as Node3D
		var life: float = float(fx["life"]) - delta
		if life <= 0.0 or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			_fx_nodes.remove_at(i)
			i -= 1
			continue
		var vel: Vector3 = fx["vel"]
		n.position += vel * delta
		n.scale = Vector3.ONE * clampf(life * 2.2, 0.1, 1.0)
		fx["life"] = life
		_fx_nodes[i] = fx
		i -= 1


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


## ── 13. R 秒重打 / 高位 RT 撤离 / 回调 ──
func reset_fight() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false

	for w in _wedges:
		var wn: Node = w.get("node")
		if is_instance_valid(wn):
			wn.queue_free()
	_wedges.clear()
	for fx in _fx_nodes:
		var fn: Node = fx.get("node")
		if is_instance_valid(fn):
			fn.queue_free()
	_fx_nodes.clear()
	for p in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(p):
			p.queue_free()

	for i in range(INITIAL_ROOM_SPECS.size()):
		var spec: Dictionary = INITIAL_ROOM_SPECS[i]
		var col: int = int(spec["col"])
		var row: int = int(spec["row"])
		var d: Dictionary = rooms[i]
		d["col"] = col
		d["row"] = row
		d["last_step_delta"] = Vector3.ZERO
		(d["node"] as Node3D).position = cell_origin(col, row)
		rooms[i] = d

	empty_cell = INITIAL_EMPTY_CELL
	slide_state = SlideState.IDLE
	sliding_room_id = -1
	slide_timer = 0.0
	anti_pinch_timer = 0.0
	empty_slot_red_lock_timer = 0.0
	pressure_burst_active_timer = 0.0
	pressure_cooldown = 0.0
	arc_cooldown = 0.0
	last_slid_room_id = -1
	last_slid_fresh = false
	opening_demo_timer = OPENING_DEMO_DURATION
	_p2_lock_cd = P2_EMPTY_RED_LOCK_INTERVAL
	_escape_hold_timer = 0.0
	_last_hurricane_time = -10.0

	slides_completed = 0
	y_slides_count = 0
	d60_remote_slides = 0
	boss_hijack_slides = 0
	hijacks_cancelled_by_player = 0
	anti_pinch_pushes = 0
	hurricanes_fired = 0
	arc_shatters_fired = 0
	lt_welds_triggered = 0
	wedges_destroyed = 0
	vacuum_chime_blocked_count = 0
	combo_chain_count = 0
	red_locks_triggered = 0
	last_chain_damage = 0

	if player != null:
		player.reset_for_playground(PLAYER_START_POS)
		player.collision_mask = 1
		player.gravity_strength = BASE_GRAVITY * chamber_gravity_ratio
		player.set_in_vacuum(chamber_in_vacuum)
	if boss != null:
		boss.set_gravity_ratio(chamber_gravity_ratio)
		boss.force_retry_reset()

	_update_highlighted_room()
	_update_empty_slot_visual()
	_update_d48_claw_visual(0.016)
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重置！先按 [Y] 挪开下高压电舱 → 打通鼓风×抽气风道轰 14 HP！", Color(1.0, 0.88, 0.34))


func _on_escape_entered(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = true
		_show_toast("高位撤离龛：按住 [RT] 0.6s 返回总菜单", Color(0.46, 0.96, 1.0))


func _on_escape_exited(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = false
		_escape_hold_timer = 0.0


func _escape_to_hub() -> void:
	Engine.time_scale = 1.0
	if boss != null and not boss.permanently_defeated:
		boss.force_retry_reset()
	var switcher := get_node_or_null("/root/SceneSwitcher")
	if switcher != null and switcher.has_method("goto_scene"):
		switcher.call("goto_scene", "res://scenes/proto_hub.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/proto_hub.tscn")


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or (player != null and player.has_swallowed_projectile):
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_active = false
	if player == null or not player.has_swallowed_projectile:
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(0.92, 0.96, 1.0, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.72, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase == 2:
		_p2_lock_cd = 4.0
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	_refresh_boss_hud()
	_spawn_spark_burst(boss.get_hit_center(), 20, Color(0.32, 0.98, 0.62))
	_show_toast("✓ 胜利！总调配压铸闸卫绿眸安息（按 R 再战）", Color(0.46, 0.98, 0.68))


## ── 14. HUD 刷新 ──
func _build_hp_pips() -> void:
	if hp_row == null:
		return
	for child in hp_row.get_children():
		child.queue_free()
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
			boss_phase_label.text = "✓ 绿眸安息"
			boss_phase_label.add_theme_color_override("font_color", Color(0.46, 0.98, 0.68))
		elif boss.phase == 2:
			boss_phase_label.text = "P2 · 红锁空槽"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.38, 0.22))
		else:
			boss_phase_label.text = "P1 · 拼房调配"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.34))
	if bay_status_label != null:
		if empty_slot_red_lock_timer > 0.0:
			bay_status_label.text = "空槽红锁：%.1fs" % empty_slot_red_lock_timer
			bay_status_label.add_theme_color_override("font_color", Color(1.0, 0.30, 0.22))
		elif slide_state == SlideState.WARN:
			bay_status_label.text = "滑轨预警：0.3s 防夹！"
			bay_status_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.22))
		elif slide_state == SlideState.SLIDING:
			bay_status_label.text = "D-48 巨爪移房中..."
			bay_status_label.add_theme_color_override("font_color", Color(0.46, 0.98, 1.0))
		else:
			var hl: Dictionary = get_room_by_id(highlighted_room_id)
			var hl_name: String = String(hl["label"]) if not hl.is_empty() else "无"
			bay_status_label.text = "亮黄目标：%s ([Y] 移)" % hl_name
			bay_status_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.30))
	if combo_status_label != null:
		combo_status_label.text = "飓风 %d · 劈甲 %d · 连套 %d" % [hurricanes_fired, arc_shatters_fired, combo_chain_count]
	if boss_state_label != null:
		boss_state_label.text = boss.get_state_display_text()
	if priority_label != null:
		var env_tag: String = ""
		if chamber_gravity_ratio <= 0.01:
			env_tag += " · [0.0g]"
		elif absf(chamber_gravity_ratio - 1.0) > 0.05:
			env_tag += " · [%.1fg]" % chamber_gravity_ratio
		if chamber_in_vacuum:
			env_tag += " · [真空:踩地敲Y]"
		if boss.is_defeated:
			priority_label.text = "✓ 已停机安息！按 [R] 再战或高位 [RT] 退出" + env_tag
			priority_label.add_theme_color_override("font_color", Color(0.46, 0.98, 0.68))
		elif boss.state == BossSlidingBay.BossState.DOOR_RAM_WINDUP:
			priority_label.text = "▶ 红激光冲门！快按 [B+LB] 震履带打滑撞墙/入舱" + env_tag
			priority_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.24))
		elif boss.state == BossSlidingBay.BossState.HIJACK_WINDUP:
			priority_label.text = "▶ Boss 正在劫持滑轨！快按 [X] 抽击或 [Y] 抢先打断" + env_tag
			priority_label.add_theme_color_override("font_color", Color(1.0, 0.70, 0.20))
		elif player != null and player.overcharge_energy >= EevoPlayer.ULTIMATE_COST - 0.001 and boss.heavy_armor:
			priority_label.text = "▶ 爆槽满格！按 [LT/Q] 强启电焊劈甲 -12 HP + 定身 2.2s" + env_tag
			priority_label.add_theme_color_override("font_color", Color(0.46, 0.98, 1.0))
		elif boss.heavy_armor:
			priority_label.text = "▶ 蓝甲免风！按 [Y] 把电舱滑到 Boss 邻格劈甲 -12 HP" + env_tag
			priority_label.add_theme_color_override("font_color", Color(0.86, 0.60, 1.0))
		elif boss.brittle_timer > 0.0:
			priority_label.text = "▶ 脆甲破绽！快贴身 [X] 连砍 (3 HP) 或再吹风！" + env_tag
			priority_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.30))
		elif empty_slot_red_lock_timer > 0.0:
			priority_label.text = "▶ 空槽红锁中！躲激光 / 吞电丸反轰 / 砍钢楔回蓝" + env_tag
			priority_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.30))
		else:
			priority_label.text = "▶ 按 [Y] 沿金箭头滑房！打通鼓风×抽气风道轰 -14 HP" + env_tag
			priority_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.34))


func _show_toast(message: String, color: Color) -> void:
	if toast_label == null:
		return
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 3.2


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
