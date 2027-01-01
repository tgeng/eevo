extends Node3D

## 05 · 砸锤监工 Boss（F11 · 破坏 vs 修理双结局重制版）
## 设定：谐振铜晶骨牌（Resonant Brass-Crystal Dominoes）
## - 桥上 12 根应力梁由特殊「谐振铜晶」材料铸成，单根敲击只发微鸣，但按间距排成一列并连锁撞击时，
##   每次碰撞都会放大声波与动能共振，最终引发全桥级「共振脉冲」震停入侵者（共振定身 1.4s）并砸响警铃封锁竖井。
##   这就是监工与小工拼命抢修、摆齐这 12 根骨牌并等待重锤推倒的根本原因！
## 视觉基调（对齐概念画）：
## - 冷石板蓝/青灰铁维修竖井背景、钢桁架、远景慢转齿轮、银白斜天窗光柱
## - 远左：螺栓铜玻「备梁架」（10 根蜜黄铜备梁 + 可拉释放栓，最多拉 2 次每次只掉 1 根 CRACKED！）
## - 远右：石板铁斜切「配重锤」（正常重力走钢缆；0.0g 切换为液压导轨推进 on_rail=true）+ 铆接黄铜「紧急警铃」
## - 中央：宽阔铆接钢桥，12 个应力梁槽位（开局 8 根立梁锁定 + 4 个空槽），无骨牌点数！
## - 7 灯「断料槽」：仅在梁永久 SHATTERED 时减 1 灯（live_beams = 18 - destroyed_beams），CRACKED 躺地不扣灯！
## - 双结局（D-05 零错失 + 同帧双 KO 优先判 SABOTAGE_SPARE）：
##   · COMBAT_SLAY (hp <= 0 && live_beams > 11)：Boss 停机倒下，剩余钢梁变可回收钢材堆（触碰/X 收集）+ 裂毁徽章拾取。
##   · SABOTAGE_SPARE (live_beams <= 11)：Boss 戴回黄铜帽转友好 NPC_IDLE（零碰撞零伤害，[X/Y] 交谈占位）+ 蓝图柜解锁。

signal salvage_steel_collected(amount: int, total: int)
signal npc_interacted(npc_id: String, line: String)
signal ending_resolved(ending_name: String)

const HALL_MIN_X: float = -16.0
const HALL_MAX_X: float = 16.0
const HALL_MIN_Y: float = 0.0
const HALL_MAX_Y: float = 19.0
const HALL_OUTER_MIN_X: float = -17.5
const HALL_OUTER_MAX_X: float = 17.5
const HALL_OUTER_MIN_Y: float = -1.5
const HALL_OUTER_MAX_Y: float = 20.5

const CAM_FOV_DEG: float = 42.0
const CAM_BATTLE_Z: float = 22.8
const CAM_PANORAMA_Z: float = 26.8

# 核心库存与节奏常量
const TOTAL_BEAMS: int = 18
const SLOT_COUNT: int = 12
const INITIAL_STANDING_COUNT: int = 8
const INITIAL_RACK_SPARES: int = 10
const BULB_COUNT: int = 7
const WIN_SABOTAGE_LIVE_BEAMS: int = 11
const ALARM_DURATION: float = 2.7
const MAX_TOPPLES: int = 3
const MAX_BOLT_PULLS: int = 2
const BEAM_HIT_COOLDOWN: float = 0.25
const STANDING_LOCKED_HP: int = 8
const STANDING_UNSLEEVED_HP: int = 4
const DOMINO_CASCADE_STEP: float = 0.095
const DOMINO_FALL_DURATION: float = 0.16
const DOMINO_HOLD_AFTER_FALL: float = 0.45
const MINION_LIFT_DURATION: float = 1.6
const MINION_REPAIR_DURATION: float = 1.75
const DOMINO_WIDTH: float = 0.56
const DOMINO_HEIGHT: float = 2.55
const DOMINO_DEPTH: float = 0.72
const MINION_MAX_HP: int = 2
const MINION_RESPAWN_P1: float = 2.6
const MINION_RESPAWN_P2: float = 1.9
const MINION_CAP_P1: int = 5
const MINION_CAP_P2: int = 6
const RESONANCE_STUN_DURATION: float = 1.4
const RESONANCE_WAVE_RADIUS_X: float = 14.2
const RESONANCE_WAVE_MAX_Y: float = 10.0

const BRIDGE_FIRST_X: float = -8.25
const BRIDGE_LAST_X: float = 8.25
const INITIAL_STANDING_SLOTS: Array[int] = [0, 1, 2, 4, 5, 7, 8, 10]

const RACK_CENTER_X: float = -13.0
const RELEASE_BOLT_POS := Vector3(-11.1, 1.55, 0.0)
const BELL_POS := Vector3(12.2, 1.35, -0.30)
const HAMMER_HOME_Y: float = 9.6
const HAMMER_SLAM_Y: float = 2.1
const PLAYER_SPAWN := Vector3(-9.2, 0.85, 0.0)
const VENT_LEFT_POS := Vector3(-13.8, 11.4, -0.9)
const VENT_RIGHT_POS := Vector3(13.8, 11.4, -0.9)

const NPC_ID: String = "foreman_overseer"
const NPC_PLACEHOLDER_LINE: String = "……行行行，没梁修不动了。以后这间井归你管，我先歇会儿——活儿后面再派。"

const ONEWAY_SPECS: Array[Dictionary] = [
	{"name": "RackCatwalk", "pos": Vector3(-12.6, 3.2, 0.0), "size": Vector3(3.6, 0.24, 2.2)},
	{"name": "BellCatwalk", "pos": Vector3(12.2, 3.4, 0.0), "size": Vector3(3.6, 0.24, 2.2)},
]

enum SlotState {
	EMPTY,
	STANDING_LOCKED,
	STANDING_UNSLEEVED,
	FALLEN,
}

enum MinionState {
	FETCH_SPARE,
	CARRY_TO_SLOT,
	LIFT_FALLEN,
	REPAIR_DAMAGED,
	STUNNED,
	HIDE_PEEK,
	CHEER_IDLE,
}

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossDomino = $BossDomino
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime

@onready var decor_root: Node3D = $ShaftDecor
@onready var bridge_root: Node3D = $BridgeSystem
@onready var minions_root: Node3D = $MinionsRoot
@onready var salvage_root: Node3D = $SalvageRoot
@onready var oneway_root: Node3D = $OneWayPlatforms

@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeText
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel

@onready var ending_banner: CenterContainer = $HUD/EndingBanner
@onready var banner_text: Label = $HUD/EndingBanner/Panel/BannerText

@onready var bulb_row: HBoxContainer = $HUD/BossBarWrap/Panel/VBox/Header/BulbRow
@onready var hammer_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/HammerLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var rack_stat_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/RackStatLabel
@onready var alarm_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/AlarmLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 公开核心状态（供 HUD 与冒烟测试核验）
var live_beams: int = TOTAL_BEAMS
var destroyed_beams: int = 0
var bulbs_left: int = BULB_COUNT
var rack_spare_count: int = INITIAL_RACK_SPARES
var topples_completed: int = 0
var bolt_pulls_used: int = 0
var bolt_pull_available: bool = true
var bell_alarm_active: bool = false
var bell_alarm_timer: float = 0.0
var hammer_on_rail: bool = false
var chamber_gravity: float = 34.0
var vacuum_mode: bool = false
var wind_vec: Vector2 = Vector2.ZERO
var ending_type: String = "" # "" / "combat_slay" / "sabotage_spare" / "lose"
var salvage_steel_available: int = 0
var collected_salvage_steel: int = 0
var sabotage_badge_collected: bool = false
var combat_blueprint_collected: bool = false
var npc_dialogue_open: bool = false
var last_npc_line: String = ""

# 内部槽位 / 地面裂梁 / 小工 / 回收钢材
var _slot_x: Array[float] = []
var _slot_states: Array[int] = []
var _slot_hp: Array[int] = []
var _slot_cooldowns: Array[float] = []
var _slot_lift_progress: Array[float] = []
var _slot_repair_progress: Array[float] = []
var _slot_fallen_angles: Array[float] = []
var _slot_nodes: Array[Node3D] = []
var _slot_pivots: Array[Node3D] = []
var _slot_beam_meshes: Array[MeshInstance3D] = []
var _slot_sleeve_meshes: Array[MeshInstance3D] = []
var _slot_mats: Array[StandardMaterial3D] = []
var _slot_work_bars: Array[MeshInstance3D] = []
var _slot_work_mats: Array[StandardMaterial3D] = []
var _alarm_slot_idx: int = -1

# 骨牌连锁倒下与全桥共振波状态
var cascade_active: bool = false
var last_cascade_fallen_count: int = 0
var resonance_stun_triggers: int = 0
var _cascade_elapsed: float = 0.0
var _cascade_order: Array[int] = []
var _cascade_triggered: Array[bool] = []
var _cascade_angles: Array[float] = []
var _cascade_reopen_after: bool = false
var _cascade_wave_fired: bool = false
var _cascade_reset_timer: float = 0.0
var _resonance_wave_mesh: MeshInstance3D = null
var _resonance_wave_mat: StandardMaterial3D = null
var _resonance_wave_timer: float = 0.0
var _resonance_wave_duration: float = 0.95
var _resonance_line_mat: StandardMaterial3D = null

var _dropped_intact_beams: Array[Dictionary] = [] # {x, node, hp} 完好掉落备梁：小弟可捡回续用，玩家也可趁机打成裂梁
var _cracked_beams: Array[Dictionary] = [] # {x, node, last_touched_by_player}
var _minions: Array[Dictionary] = [] # {node, beam_mesh, state, x, y, carrying, target_slot, timer, lamp_mat}
var _salvage_piles: Array[Dictionary] = [] # {x, amount, node, collected}

# 可视部件引用
var _rack_beam_meshes: Array[MeshInstance3D] = []
var _release_bolt_node: Node3D = null
var _release_bolt_mat: StandardMaterial3D = null
var _bell_pivot: Node3D = null
var _bell_ring_mat: StandardMaterial3D = null
var _alarm_ring_mesh: MeshInstance3D = null
var _hammer_node: Node3D = null
var _cable_group: Node3D = null
var _hydraulic_rail_group: Node3D = null
var _sabotage_badge_node: Node3D = null
var _blueprint_locker_node: Node3D = null
var _npc_bubble_label: Label3D = null
var _gear_nodes: Array[Node3D] = []
var _gear_speeds: Array[float] = []
var _oneway_bodies: Array[Dictionary] = []

# 锤击动画 / 重置
var _hammer_anim_active: bool = false
var _hammer_anim_phase: int = 0 # 0=slam 1=dwell 2=retract
var _hammer_anim_timer: float = 0.0
var _lose_restart_timer: float = 0.0
var _bell_swing_angle: float = 0.0
var _bell_swing_vel: float = 0.0

# 玩家交互追踪（B+RB 单次冲刺限 1 套筒！）
var _iron_jet_popped_sleeve_this_pass: bool = false
var _prev_player_attack_cd: float = 0.0
var _chime_cd: float = 0.0
var _minion_spawn_timer: float = 2.6
var minions_defeated_count: int = 0
var _pending_ending_check: bool = false
var _npc_bubble_timer: float = 0.0

# 共享材质
var _brass_mat: StandardMaterial3D = null
var _brass_worn_mat: StandardMaterial3D = null
var _steel_mat: StandardMaterial3D = null
var _teal_iron_mat: StandardMaterial3D = null
var _cracked_mat: StandardMaterial3D = null
var _sleeve_mat: StandardMaterial3D = null
var _amber_mat: StandardMaterial3D = null

# UI & 镜头
var _hp_pips: Array[ColorRect] = []
var _bulb_pips: Array[ColorRect] = []
var _sys_font: SystemFont = null
var _anim_time: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.16
var _hitstop_active: bool = false
var _toast_timer: float = 0.0
var _quit_confirm_timer: float = 0.0


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_init_materials()
	_build_hp_pips()
	_build_bulb_pips()
	_build_shaft_decor()
	_build_bridge_slots()
	_build_left_spare_rack()
	_build_right_bell_and_hammer()
	_build_keepsake_props()
	_build_oneway_platforms()
	_build_npc_dialogue_bubble()
	_apply_cjk_system_font()

	player.audio_chime = audio_chime
	player.flipper_override_active = false
	player.respawn_position = PLAYER_SPAWN
	player.stats_changed.connect(_refresh_player_hud)
	player.state_feedback.connect(_show_toast)
	player.chime_started.connect(_on_player_chime_started)
	player.camera_shake_requested.connect(_on_camera_shake)
	player.hitstop_requested.connect(_on_hitstop)
	player.respawn_flash_requested.connect(_on_respawn_flash)

	boss.audio_chime = audio_chime
	boss.set_player_ref(player)
	boss.hp_changed.connect(_on_boss_hp_changed)
	boss.phase_changed.connect(_on_boss_phase_changed)
	boss.hp_zero_reached.connect(_on_boss_hp_zero)
	boss.boss_feedback.connect(_show_toast)
	boss.camera_shake_requested.connect(_on_camera_shake)
	boss.hitstop_requested.connect(_on_hitstop)
	boss.swing_hit_check.connect(_on_boss_swing_hit_check)
	boss.steam_drop_triggered.connect(_on_boss_steam_drop)
	boss.mag_clamp_slammed.connect(_on_mag_clamp_slammed)
	boss.mag_clamp_deflected.connect(_on_mag_clamp_deflected)
	boss.repair_weld_completed.connect(_on_repair_weld_completed)
	boss.repair_weld_interrupted.connect(_on_repair_weld_interrupted)
	boss.repair_weld_whiffed.connect(_on_repair_weld_whiffed)
	boss.rally_whistle_triggered.connect(_on_rally_whistle_triggered)

	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)

	_reset_inventory_and_visuals()
	spawn_minion(false)
	spawn_minion(false)
	set_chamber_gravity(player.gravity_strength)
	set_vacuum_mode(player.in_vacuum)
	_refresh_all_hud()
	_show_toast("谐振铜晶骨牌：摆齐 12 根重锤推倒会引发全桥共振定身！清光 7 灯或击破监工！", Color(1.0, 0.88, 0.44))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.physical_keycode == KEY_R:
		full_retry_reset()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_chime_cd = maxf(0.0, _chime_cd - delta)
	_tick_slot_cooldowns(delta)
	_tick_bell_swing(delta)
	_tick_hammer_animation(delta)
	_tick_domino_cascade(delta)
	_tick_resonance_wave_visual(delta)
	_update_oneway_platforms()

	if _npc_bubble_timer > 0.0:
		_npc_bubble_timer = maxf(0.0, _npc_bubble_timer - delta)
		if _npc_bubble_timer <= 0.0 and _npc_bubble_label != null:
			_npc_bubble_label.visible = false
			npc_dialogue_open = false

	if ending_type == "lose":
		_lose_restart_timer = maxf(0.0, _lose_restart_timer - delta)
		if _lose_restart_timer <= 0.0:
			full_retry_reset()
		return

	if ending_type == "combat_slay":
		_tick_salvage_and_keepsakes()
		_tick_minions(delta)
		return

	if ending_type == "sabotage_spare":
		_tick_npc_proximity_and_interact()
		_tick_salvage_and_keepsakes()
		_tick_minions(delta)
		return

	_sync_boss_weld_context()
	_tick_player_beam_interactions()
	_tick_hot_rivet_floor_cleanup()
	_tick_minions(delta)
	_tick_bell_alarm(delta)

	if _pending_ending_check:
		_pending_ending_check = false
		evaluate_dual_ending()

	if ending_type == "":
		_minion_spawn_timer -= delta
		if _minion_spawn_timer <= 0.0:
			var is_p2: bool = (boss != null and boss.phase == 2)
			_minion_spawn_timer = MINION_RESPAWN_P2 if is_p2 else MINION_RESPAWN_P1
			var cap: int = MINION_CAP_P2 if is_p2 else MINION_CAP_P1
			if _minions.size() < cap:
				spawn_minion(true)


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_decor_gears(delta)
	if boss != null and boss_state_label != null:
		boss_state_label.text = boss.get_state_label()
	_refresh_shaft_hud()

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer == 0.0 and toast_label != null:
			toast_label.text = ""
	if _quit_confirm_timer > 0.0:
		_quit_confirm_timer = maxf(0.0, _quit_confirm_timer - delta)
	if Input.is_action_just_pressed(&"pause"):
		if _quit_confirm_timer > 0.0:
			get_tree().quit()
			return
		_quit_confirm_timer = 1.5
		_show_toast("1.5 秒内再按一次 Esc / Start 退出", Color(1.0, 0.82, 0.36))


# ── 材质与环境装饰（冷石板蓝竖井 × 暖蜜黄铜备梁架 & 警铃）──

func _init_materials() -> void:
	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = Color(0.90, 0.68, 0.24)
	_brass_mat.metallic = 0.84
	_brass_mat.roughness = 0.28

	_brass_worn_mat = StandardMaterial3D.new()
	_brass_worn_mat.albedo_color = Color(0.76, 0.56, 0.24)
	_brass_worn_mat.metallic = 0.68
	_brass_worn_mat.roughness = 0.42

	_steel_mat = StandardMaterial3D.new()
	_steel_mat.albedo_color = Color(0.24, 0.29, 0.34)
	_steel_mat.metallic = 0.78
	_steel_mat.roughness = 0.44

	_teal_iron_mat = StandardMaterial3D.new()
	_teal_iron_mat.albedo_color = Color(0.18, 0.28, 0.31)
	_teal_iron_mat.metallic = 0.62
	_teal_iron_mat.roughness = 0.48

	_sleeve_mat = StandardMaterial3D.new()
	_sleeve_mat.albedo_color = Color(0.15, 0.19, 0.22)
	_sleeve_mat.metallic = 0.84
	_sleeve_mat.roughness = 0.34

	_cracked_mat = StandardMaterial3D.new()
	_cracked_mat.albedo_color = Color(1.0, 0.58, 0.18)
	_cracked_mat.emission_enabled = true
	_cracked_mat.emission = Color(1.0, 0.46, 0.10)
	_cracked_mat.emission_energy_multiplier = 2.0

	_amber_mat = StandardMaterial3D.new()
	_amber_mat.albedo_color = Color(0.96, 0.70, 0.20)
	_amber_mat.metallic = 0.28
	_amber_mat.roughness = 0.56


func _build_shaft_decor() -> void:
	if decor_root == null:
		return
	# 远景钢桁架立柱
	for tx in [-11.0, -5.5, 0.0, 5.5, 11.0]:
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.45, 19.0, 0.55)
		beam.mesh = bm
		beam.position = Vector3(tx, 9.5, -3.4)
		beam.set_surface_override_material(0, _steel_mat)
		decor_root.add_child(beam)

	# 横向钢桁架
	for ty in [6.2, 12.6]:
		var cross := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(32.0, 0.42, 0.52)
		cross.mesh = cm
		cross.position = Vector3(0.0, ty, -3.1)
		cross.set_surface_override_material(0, _teal_iron_mat)
		decor_root.add_child(cross)

	# 雾银斜射天窗光柱（无碰撞纯背景层次）
	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shaft_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shaft_mat.albedo_color = Color(0.76, 0.88, 0.96, 0.065)
	for sx in [-6.8, -0.4, 5.2]:
		var ray := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(3.1, 22.0, 0.1)
		ray.mesh = rm
		ray.position = Vector3(sx, 9.8, -4.6)
		ray.rotation.z = -0.22
		ray.set_surface_override_material(0, shaft_mat)
		decor_root.add_child(ray)

	# 远景慢转大齿轮
	_gear_nodes.clear()
	_gear_speeds.clear()
	var gear_specs: Array[Dictionary] = [
		{"pos": Vector3(-7.6, 13.8, -4.8), "r": 2.9, "spd": 0.16},
		{"pos": Vector3(0.6, 10.6, -5.0), "r": 3.4, "spd": -0.11},
		{"pos": Vector3(8.2, 14.2, -4.8), "r": 2.4, "spd": 0.21},
	]
	for gs in gear_specs:
		var g := Node3D.new()
		g.position = gs["pos"]
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		var rad: float = float(gs["r"])
		tm.inner_radius = rad * 0.72
		tm.outer_radius = rad
		tm.rings = 24
		tm.ring_segments = 8
		ring.mesh = tm
		ring.rotation.x = PI * 0.5
		ring.set_surface_override_material(0, _teal_iron_mat)
		g.add_child(ring)
		for sp in range(4):
			var bar := MeshInstance3D.new()
			var bbm := BoxMesh.new()
			bbm.size = Vector3(rad * 1.9, 0.28, 0.20)
			bar.mesh = bbm
			bar.rotation.z = float(sp) * (PI * 0.25)
			bar.set_surface_override_material(0, _teal_iron_mat)
			g.add_child(bar)
		decor_root.add_child(g)
		_gear_nodes.append(g)
		_gear_speeds.append(float(gs["spd"]))

	# 左右上方维修通风口（COMBAT_SLAY 幸存小工探头处）
	for vp in [VENT_LEFT_POS, VENT_RIGHT_POS]:
		var vent := MeshInstance3D.new()
		var vm := BoxMesh.new()
		vm.size = Vector3(2.2, 1.35, 0.65)
		vent.mesh = vm
		vent.position = vp
		vent.set_surface_override_material(0, _sleeve_mat)
		decor_root.add_child(vent)

	# 铆接钢桥底座装饰条
	var deck_trim := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(19.2, 0.30, 2.75)
	deck_trim.mesh = dm
	deck_trim.position = Vector3(0.0, -0.08, 0.0)
	deck_trim.set_surface_override_material(0, _steel_mat)
	decor_root.add_child(deck_trim)


func _update_decor_gears(delta: float) -> void:
	for i in range(_gear_nodes.size()):
		_gear_nodes[i].rotation.z += _gear_speeds[i] * delta


# ── 中央 12 槽应力梁桥 ──

func _build_bridge_slots() -> void:
	_slot_x.clear()
	_slot_states.clear()
	_slot_hp.clear()
	_slot_cooldowns.clear()
	_slot_lift_progress.clear()
	_slot_repair_progress.clear()
	_slot_fallen_angles.clear()
	_slot_nodes.clear()
	_slot_pivots.clear()
	_slot_beam_meshes.clear()
	_slot_sleeve_meshes.clear()
	_slot_mats.clear()
	_slot_work_bars.clear()
	_slot_work_mats.clear()

	# 沿桥面铺设谐振铜晶导轨条，直观表达“12 根骨牌连成一条共振链直通警铃与重锤”
	_resonance_line_mat = StandardMaterial3D.new()
	_resonance_line_mat.albedo_color = Color(0.28, 0.78, 0.84)
	_resonance_line_mat.emission_enabled = true
	_resonance_line_mat.emission = Color(0.22, 0.82, 0.90)
	_resonance_line_mat.emission_energy_multiplier = 0.65
	var conduit := MeshInstance3D.new()
	conduit.name = "ResonanceConduitStrip"
	var cmesh := BoxMesh.new()
	cmesh.size = Vector3((BRIDGE_LAST_X - BRIDGE_FIRST_X) + 3.2, 0.08, 0.28)
	conduit.mesh = cmesh
	conduit.position = Vector3(1.1, 0.04, 0.56)
	conduit.set_surface_override_material(0, _resonance_line_mat)
	bridge_root.add_child(conduit)

	# 全桥共振扩散波环（骨牌连锁倒下时放大扫过整个竖井）
	_resonance_wave_mat = StandardMaterial3D.new()
	_resonance_wave_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_resonance_wave_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_resonance_wave_mat.albedo_color = Color(1.0, 0.78, 0.26, 0.0)
	_resonance_wave_mesh = MeshInstance3D.new()
	_resonance_wave_mesh.name = "ResonanceShockwaveRing"
	var rwm := TorusMesh.new()
	rwm.inner_radius = 0.86
	rwm.outer_radius = 1.0
	rwm.rings = 40
	rwm.ring_segments = 12
	_resonance_wave_mesh.mesh = rwm
	_resonance_wave_mesh.rotation.x = PI * 0.5
	_resonance_wave_mesh.position = Vector3(0.0, 1.35, 0.85)
	_resonance_wave_mesh.set_surface_override_material(0, _resonance_wave_mat)
	_resonance_wave_mesh.visible = false
	bridge_root.add_child(_resonance_wave_mesh)

	for i in range(SLOT_COUNT):
		var t: float = float(i) / float(SLOT_COUNT - 1)
		var sx: float = lerpf(BRIDGE_FIRST_X, BRIDGE_LAST_X, t)
		_slot_x.append(sx)
		_slot_states.append(SlotState.EMPTY)
		_slot_hp.append(0)
		_slot_cooldowns.append(0.0)
		_slot_lift_progress.append(0.0)
		_slot_repair_progress.append(0.0)
		_slot_fallen_angles.append(1.26)

		var root := Node3D.new()
		root.name = "BridgeSlot_%02d" % i
		root.position = Vector3(sx, 0.0, -0.10)
		bridge_root.add_child(root)

		# 槽位底框（空槽清晰可读）
		var socket := MeshInstance3D.new()
		var skm := BoxMesh.new()
		skm.size = Vector3(0.86, 0.16, 1.35)
		socket.mesh = skm
		socket.position = Vector3(0.0, 0.06, 0.0)
		socket.set_surface_override_material(0, _sleeve_mat)
		root.add_child(socket)

		# 底部铰链枢轴：旋转 Z 时骨牌从桥面根部真实倾倒，不会穿地！
		var pivot := Node3D.new()
		pivot.name = "DominoPivot"
		pivot.position = Vector3(0.0, 0.08, 0.0)
		root.add_child(pivot)

		# 立柱谐振铜晶骨牌（无点数！）
		var bmat := _brass_mat.duplicate() as StandardMaterial3D
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.56, 2.55, 0.72)
		beam.mesh = bm
		beam.position = Vector3(0.0, 1.24, 0.0)
		beam.set_surface_override_material(0, bmat)
		pivot.add_child(beam)

		# 骨牌顶部谐振晶带（提示特殊材料：相互撞击会亮起放大共振）
		var crest := MeshInstance3D.new()
		var crm := BoxMesh.new()
		crm.size = Vector3(0.60, 0.22, 0.76)
		crest.mesh = crm
		crest.position = Vector3(0.0, 0.92, 0.0)
		crest.set_surface_override_material(0, _resonance_line_mat)
		beam.add_child(crest)

		# 深铁锁紧套筒（STANDING_LOCKED 时可见，B+RB 弹飞！）
		var sleeve := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.76, 0.56, 0.90)
		sleeve.mesh = sm
		sleeve.position = Vector3(0.0, 1.17, 0.0)
		sleeve.set_surface_override_material(0, _sleeve_mat)
		pivot.add_child(sleeve)

		# 槽位上方微型工作进度条（扶起倒地=青色 / 修理受损=琥珀金，平隐藏不遮挡画面）
		var wmat := StandardMaterial3D.new()
		wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wmat.albedo_color = Color(0.38, 0.94, 0.96)
		var wbar := MeshInstance3D.new()
		wbar.name = "WorkProgressBar"
		var wbm := BoxMesh.new()
		wbm.size = Vector3(0.92, 0.12, 0.12)
		wbar.mesh = wbm
		wbar.position = Vector3(0.0, 2.95, 0.55)
		wbar.set_surface_override_material(0, wmat)
		wbar.visible = false
		root.add_child(wbar)

		_slot_nodes.append(root)
		_slot_pivots.append(pivot)
		_slot_beam_meshes.append(beam)
		_slot_sleeve_meshes.append(sleeve)
		_slot_mats.append(bmat)
		_slot_work_bars.append(wbar)
		_slot_work_mats.append(wmat)


# ── 远左：螺栓铜玻备梁架（10 根备梁 + 释放栓）──

func _build_left_spare_rack() -> void:
	var rack := Node3D.new()
	rack.name = "SpareBeamRack"
	rack.position = Vector3(RACK_CENTER_X, 0.0, -0.45)
	bridge_root.add_child(rack)

	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(3.4, 5.2, 1.55)
	frame.mesh = fm
	frame.position = Vector3(0.0, 2.6, -0.15)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.58, 0.74, 0.76, 0.24)
	glass_mat.roughness = 0.16
	frame.set_surface_override_material(0, glass_mat)
	rack.add_child(frame)

	# 铜边框柱
	for sx in [-1.68, 1.68]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.24, 5.3, 1.66)
		post.mesh = pm
		post.position = Vector3(sx, 2.65, -0.15)
		post.set_surface_override_material(0, _brass_worn_mat)
		rack.add_child(post)

	# 10 根整齐码放的蜜黄铜备梁
	_rack_beam_meshes.clear()
	for i in range(INITIAL_RACK_SPARES):
		var col: int = i % 2
		var row: int = i / 2
		var bm := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.18, 0.56, 0.85)
		bm.mesh = box
		bm.position = Vector3(-0.68 + col * 1.36, 0.55 + row * 0.88, -0.10)
		bm.set_surface_override_material(0, _brass_mat)
		rack.add_child(bm)
		_rack_beam_meshes.append(bm)

	# 可拉释放栓（最多拉 2 次：P1 #1、P2 #2，每次只掉 1 根 CRACKED！）
	_release_bolt_node = Node3D.new()
	_release_bolt_node.name = "RackReleaseBolt"
	_release_bolt_node.position = RELEASE_BOLT_POS
	bridge_root.add_child(_release_bolt_node)

	_release_bolt_mat = StandardMaterial3D.new()
	_release_bolt_mat.albedo_color = Color(0.98, 0.42, 0.18)
	_release_bolt_mat.emission_enabled = true
	_release_bolt_mat.emission = Color(1.0, 0.36, 0.12)
	_release_bolt_mat.emission_energy_multiplier = 2.0

	var handle := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.28
	hm.bottom_radius = 0.28
	hm.height = 0.72
	handle.mesh = hm
	handle.rotation.z = PI * 0.5
	handle.set_surface_override_material(0, _release_bolt_mat)
	_release_bolt_node.add_child(handle)

	var lbl := Label3D.new()
	lbl.text = "释放栓\nX/J"
	lbl.font_size = 26
	lbl.pixel_size = 0.011
	lbl.position = Vector3(0.0, 0.86, 0.55)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.modulate = Color(1.0, 0.78, 0.36)
	lbl.outline_size = 6
	lbl.outline_modulate = Color(0.04, 0.06, 0.09)
	if _sys_font != null:
		lbl.font = _sys_font
	_release_bolt_node.add_child(lbl)


# ── 远右：黄铜紧急警铃 & 斜切石板铁配重锤（支持钢缆 / 0.0g 液压导轨双模式）──

func _build_right_bell_and_hammer() -> void:
	# 黄铜警铃底座
	var bell_root := Node3D.new()
	bell_root.name = "EmergencyBell"
	bell_root.position = BELL_POS
	bridge_root.add_child(bell_root)

	_bell_pivot = Node3D.new()
	bell_root.add_child(_bell_pivot)

	_bell_ring_mat = _brass_mat.duplicate() as StandardMaterial3D
	var bell_dome := MeshInstance3D.new()
	var bdm := SphereMesh.new()
	bdm.radius = 0.96
	bdm.height = 1.92
	bell_dome.mesh = bdm
	bell_dome.scale = Vector3(1.0, 1.0, 0.52)
	bell_dome.set_surface_override_material(0, _bell_ring_mat)
	_bell_pivot.add_child(bell_dome)

	_alarm_ring_mesh = MeshInstance3D.new()
	var arm := TorusMesh.new()
	arm.inner_radius = 1.18
	arm.outer_radius = 1.38
	arm.rings = 24
	arm.ring_segments = 8
	_alarm_ring_mesh.mesh = arm
	_alarm_ring_mesh.rotation.x = PI * 0.5
	var alarm_mat := StandardMaterial3D.new()
	alarm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	alarm_mat.albedo_color = Color(1.0, 0.24, 0.14)
	_alarm_ring_mesh.set_surface_override_material(0, alarm_mat)
	_alarm_ring_mesh.visible = false
	bell_root.add_child(_alarm_ring_mesh)

	# 钢缆（正常重力模式显示）
	_cable_group = Node3D.new()
	_cable_group.name = "HammerCables"
	bridge_root.add_child(_cable_group)
	for ox in [-0.72, 0.72]:
		var cable := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.06
		cm.height = 11.5
		cable.mesh = cm
		cable.position = Vector3(BELL_POS.x + ox, 13.0, -0.30)
		cable.set_surface_override_material(0, _sleeve_mat)
		_cable_group.add_child(cable)

	# 0.0g 液压导轨活塞（零重力模式自动切换，杜绝假重力自由落体！）
	_hydraulic_rail_group = Node3D.new()
	_hydraulic_rail_group.name = "HydraulicPistonRail"
	_hydraulic_rail_group.visible = false
	bridge_root.add_child(_hydraulic_rail_group)
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.32, 0.88, 0.92)
	rail_mat.emission_enabled = true
	rail_mat.emission = Color(0.24, 0.80, 0.88)
	rail_mat.emission_energy_multiplier = 1.4
	var piston := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.28
	pm.bottom_radius = 0.28
	pm.height = 11.5
	piston.mesh = pm
	piston.position = Vector3(BELL_POS.x, 13.0, -0.30)
	piston.set_surface_override_material(0, _teal_iron_mat)
	_hydraulic_rail_group.add_child(piston)
	for ox in [-0.88, 0.88]:
		var track := MeshInstance3D.new()
		var trm := BoxMesh.new()
		trm.size = Vector3(0.18, 12.2, 0.22)
		track.mesh = trm
		track.position = Vector3(BELL_POS.x + ox, 10.6, -0.30)
		track.set_surface_override_material(0, rail_mat)
		_hydraulic_rail_group.add_child(track)

	# 石板铁斜切配重锤本体
	_hammer_node = Node3D.new()
	_hammer_node.name = "CounterweightHammer"
	_hammer_node.position = Vector3(BELL_POS.x, HAMMER_HOME_Y, -0.20)
	bridge_root.add_child(_hammer_node)

	var hbody := MeshInstance3D.new()
	var hbm := BoxMesh.new()
	hbm.size = Vector3(2.8, 3.0, 1.55)
	hbody.mesh = hbm
	hbody.set_surface_override_material(0, _steel_mat)
	_hammer_node.add_child(hbody)

	var hcap := MeshInstance3D.new()
	var hcm := PrismMesh.new()
	hcm.size = Vector3(2.85, 0.9, 1.60)
	hcap.mesh = hcm
	hcap.rotation.z = PI
	hcap.position = Vector3(0.0, -1.88, 0.0)
	hcap.set_surface_override_material(0, _teal_iron_mat)
	_hammer_node.add_child(hcap)


# ── D-05 零错失纪念品 / 蓝图柜道具 ──

func _build_keepsake_props() -> void:
	# 1. 备梁架旁裂毁徽章（COMBAT_SLAY 后拾取，不丢任何支线纪念）
	_sabotage_badge_node = Node3D.new()
	_sabotage_badge_node.name = "SabotageBadgePickup"
	_sabotage_badge_node.position = Vector3(-10.5, 0.55, 0.35)
	_sabotage_badge_node.visible = false
	var bmesh := MeshInstance3D.new()
	var bbm := CylinderMesh.new()
	bbm.top_radius = 0.34
	bbm.bottom_radius = 0.34
	bbm.height = 0.14
	bbm.radial_segments = 6
	bmesh.mesh = bbm
	bmesh.rotation.x = PI * 0.5
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.55, 0.62, 0.68)
	bmat.emission_enabled = true
	bmat.emission = Color(0.45, 0.78, 0.88)
	bmat.emission_energy_multiplier = 0.85
	bmesh.set_surface_override_material(0, bmat)
	_sabotage_badge_node.add_child(bmesh)
	salvage_root.add_child(_sabotage_badge_node)

	# 2. 右侧解锁蓝图柜（SABOTAGE_SPARE 后拾取战斗插件蓝图）
	_blueprint_locker_node = Node3D.new()
	_blueprint_locker_node.name = "BlueprintLockerPickup"
	_blueprint_locker_node.position = Vector3(10.6, 0.85, 0.30)
	_blueprint_locker_node.visible = false
	var lbox := MeshInstance3D.new()
	var lbm := BoxMesh.new()
	lbm.size = Vector3(0.95, 1.35, 0.65)
	lbox.mesh = lbm
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.28, 0.78, 0.92)
	lmat.emission_enabled = true
	lmat.emission = Color(0.22, 0.86, 0.98)
	lmat.emission_energy_multiplier = 1.15
	lbox.set_surface_override_material(0, lmat)
	_blueprint_locker_node.add_child(lbox)
	salvage_root.add_child(_blueprint_locker_node)


func _build_npc_dialogue_bubble() -> void:
	_npc_bubble_label = Label3D.new()
	_npc_bubble_label.name = "NpcDialogueBubble"
	_npc_bubble_label.text = ""
	_npc_bubble_label.font_size = 28
	_npc_bubble_label.pixel_size = 0.011
	_npc_bubble_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_npc_bubble_label.no_depth_test = true
	_npc_bubble_label.modulate = Color(0.98, 0.95, 0.86)
	_npc_bubble_label.outline_size = 7
	_npc_bubble_label.outline_modulate = Color(0.05, 0.08, 0.11, 0.96)
	_npc_bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_npc_bubble_label.width = 480.0
	if _sys_font != null:
		_npc_bubble_label.font = _sys_font
	_npc_bubble_label.visible = false
	add_child(_npc_bubble_label)


# ── 库存、槽位、裂梁与 7 灯断料槽（绝对守恒！）──

func get_slot_state(slot_idx: int) -> int:
	if slot_idx < 0 or slot_idx >= SLOT_COUNT:
		return SlotState.EMPTY
	return _slot_states[slot_idx]


func get_slot_hp(slot_idx: int) -> int:
	if slot_idx < 0 or slot_idx >= SLOT_COUNT:
		return 0
	return _slot_hp[slot_idx]


func get_standing_count() -> int:
	var c: int = 0
	for st in _slot_states:
		if st == SlotState.STANDING_LOCKED or st == SlotState.STANDING_UNSLEEVED:
			c += 1
	return c


func get_fallen_count() -> int:
	var c: int = 0
	for st in _slot_states:
		if st == SlotState.FALLEN:
			c += 1
	return c


func get_dropped_intact_count() -> int:
	return _dropped_intact_beams.size()


func get_cracked_floor_count() -> int:
	return _cracked_beams.size()


func get_carrying_beam_count() -> int:
	var c: int = 0
	for m in _minions:
		if bool(m.get("carrying", false)):
			c += 1
	return c


func get_minion_count() -> int:
	return _minions.size()


func get_conservation_total() -> int:
	return get_standing_count() + get_fallen_count() + rack_spare_count + get_carrying_beam_count() + _dropped_intact_beams.size() + _cracked_beams.size() + destroyed_beams


func _recompute_inventory_metrics() -> void:
	live_beams = TOTAL_BEAMS - destroyed_beams
	bulbs_left = clampi(BULB_COUNT - destroyed_beams, 0, BULB_COUNT)
	_refresh_bulb_pips()


func _reset_inventory_and_visuals() -> void:
	destroyed_beams = 0
	rack_spare_count = INITIAL_RACK_SPARES
	topples_completed = 0
	bolt_pulls_used = 0
	bolt_pull_available = true
	bell_alarm_active = false
	bell_alarm_timer = 0.0
	_alarm_slot_idx = -1
	ending_type = ""
	salvage_steel_available = 0
	collected_salvage_steel = 0
	sabotage_badge_collected = false
	combat_blueprint_collected = false
	npc_dialogue_open = false
	last_npc_line = ""
	_pending_ending_check = false
	_hammer_anim_active = false
	_lose_restart_timer = 0.0
	_iron_jet_popped_sleeve_this_pass = false
	cascade_active = false
	last_cascade_fallen_count = 0
	resonance_stun_triggers = 0
	_cascade_elapsed = 0.0
	_cascade_order.clear()
	_cascade_triggered.clear()
	_cascade_angles.clear()
	_cascade_reopen_after = false
	_cascade_wave_fired = false
	_cascade_reset_timer = 0.0
	_resonance_wave_timer = 0.0
	minions_defeated_count = 0
	_minion_spawn_timer = MINION_RESPAWN_P1
	if _resonance_wave_mesh != null:
		_resonance_wave_mesh.visible = false
	if _resonance_line_mat != null:
		_resonance_line_mat.emission_energy_multiplier = 0.65

	for db in _dropped_intact_beams:
		var dn := db.get("node") as Node
		if dn != null and is_instance_valid(dn):
			dn.queue_free()
	_dropped_intact_beams.clear()

	for c in _cracked_beams:
		var n := c.get("node") as Node
		if n != null and is_instance_valid(n):
			n.queue_free()
	_cracked_beams.clear()

	for m in _minions:
		var mn := m.get("node") as Node
		if mn != null and is_instance_valid(mn):
			mn.queue_free()
	_minions.clear()

	for sp in _salvage_piles:
		var sn := sp.get("node") as Node
		if sn != null and is_instance_valid(sn):
			sn.queue_free()
	_salvage_piles.clear()

	if _sabotage_badge_node != null:
		_sabotage_badge_node.visible = false
	if _blueprint_locker_node != null:
		_blueprint_locker_node.visible = false
	if _npc_bubble_label != null:
		_npc_bubble_label.visible = false
	if _hammer_node != null:
		_hammer_node.position.y = HAMMER_HOME_Y
	if _alarm_ring_mesh != null:
		_alarm_ring_mesh.visible = false
	if ending_banner != null:
		ending_banner.visible = false

	for i in range(SLOT_COUNT):
		var standing: bool = INITIAL_STANDING_SLOTS.has(i)
		_slot_states[i] = SlotState.STANDING_LOCKED if standing else SlotState.EMPTY
		_slot_hp[i] = STANDING_LOCKED_HP if standing else 0
		_slot_cooldowns[i] = 0.0
		_slot_lift_progress[i] = 1.0 if standing else 0.0
		_slot_repair_progress[i] = 0.0
		_slot_fallen_angles[i] = 1.26
		_update_slot_visual(i)

	_recompute_inventory_metrics()
	_refresh_rack_visuals()


func _update_slot_visual(i: int) -> void:
	var st: int = _slot_states[i]
	var pivot: Node3D = _slot_pivots[i] if i < _slot_pivots.size() else null
	var beam: MeshInstance3D = _slot_beam_meshes[i]
	var sleeve: MeshInstance3D = _slot_sleeve_meshes[i]
	var mat: StandardMaterial3D = _slot_mats[i]
	var wbar: MeshInstance3D = _slot_work_bars[i] if i < _slot_work_bars.size() else null
	var wmat: StandardMaterial3D = _slot_work_mats[i] if i < _slot_work_mats.size() else null
	if st == SlotState.EMPTY:
		beam.visible = false
		sleeve.visible = false
		if wbar != null:
			wbar.visible = false
		if pivot != null:
			pivot.rotation.z = 0.0
		return
	if st == SlotState.FALLEN:
		beam.visible = true
		sleeve.visible = false
		beam.rotation.z = 0.0
		if pivot != null and not cascade_active:
			var prog: float = clampf(_slot_lift_progress[i], 0.0, 1.0)
			pivot.rotation.z = lerpf(_slot_fallen_angles[i], 0.0, prog)
		mat.albedo_color = Color(0.96, 0.72, 0.28)
		mat.emission_enabled = true
		mat.emission = Color(0.35, 0.86, 0.94)
		mat.emission_energy_multiplier = 0.65
		if wbar != null and wmat != null:
			var lprog: float = clampf(_slot_lift_progress[i], 0.0, 1.0)
			wbar.visible = (lprog > 0.02 and lprog < 1.0)
			wbar.position.y = 1.65 + lprog * 1.30
			wbar.scale.x = maxf(0.08, lprog)
			wmat.albedo_color = Color(0.38, 0.94, 0.96)
		return
	beam.visible = true
	var cur_hp: int = _slot_hp[i]
	if st == SlotState.STANDING_LOCKED:
		sleeve.visible = true
		if pivot != null and not cascade_active:
			pivot.rotation.z = 0.0
		beam.rotation.z = 0.0
		if cur_hp >= STANDING_LOCKED_HP:
			mat.albedo_color = Color(0.90, 0.68, 0.24)
			mat.emission_enabled = false
		else:
			# 8 -> 6 受损：微微泛琥珀提示已松动
			mat.albedo_color = Color(0.96, 0.64, 0.20)
			mat.emission_enabled = true
			mat.emission = Color(0.98, 0.56, 0.14)
			mat.emission_energy_multiplier = 0.45
	else:
		sleeve.visible = false
		if pivot != null and not cascade_active:
			pivot.rotation.z = 0.08 if cur_hp > 2 else 0.14
		beam.rotation.z = 0.0
		if cur_hp > 2:
			mat.albedo_color = Color(1.0, 0.68, 0.20)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.52, 0.14)
			mat.emission_energy_multiplier = 0.95
		else:
			# 剩 2 HP：明显橙红预警，再打 1 下即倒成裂梁
			mat.albedo_color = Color(1.0, 0.42, 0.16)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.26, 0.10)
			mat.emission_energy_multiplier = 1.65
	if wbar != null and wmat != null:
		var rprog: float = clampf(_slot_repair_progress[i], 0.0, 1.0)
		wbar.visible = (rprog > 0.02 and rprog < 1.0 and cur_hp < STANDING_LOCKED_HP)
		wbar.position.y = 2.95
		wbar.scale.x = maxf(0.08, rprog)
		wmat.albedo_color = Color(1.0, 0.82, 0.24)


func _refresh_rack_visuals() -> void:
	for i in range(_rack_beam_meshes.size()):
		_rack_beam_meshes[i].visible = i < rack_spare_count
	if _release_bolt_node != null and _release_bolt_mat != null:
		var usable: bool = bolt_pull_available and bolt_pulls_used < MAX_BOLT_PULLS and rack_spare_count > 0 and ending_type == ""
		_release_bolt_node.visible = bolt_pulls_used < MAX_BOLT_PULLS
		_release_bolt_mat.albedo_color = Color(0.98, 0.42, 0.18) if usable else Color(0.32, 0.36, 0.40)
		_release_bolt_mat.emission_energy_multiplier = 2.2 if usable else 0.0


func _spawn_dropped_intact_beam(world_x: float) -> int:
	var clamped_x: float = clampf(world_x, -10.8, 10.6)
	var bnode := Node3D.new()
	bnode.name = "DroppedIntactSpareBeam"
	bnode.position = Vector3(clamped_x, DOMINO_WIDTH * 0.5, 0.16)
	var bm := MeshInstance3D.new()
	var box := BoxMesh.new()
	# 与站立骨牌完全一致的尺寸（2.55 × 0.56 × 0.72 横卧）
	box.size = Vector3(DOMINO_HEIGHT, DOMINO_WIDTH, DOMINO_DEPTH)
	bm.mesh = box
	bm.rotation.z = randf_range(-0.04, 0.04)
	bm.set_surface_override_material(0, _brass_mat)
	bnode.add_child(bm)
	# 顶部细青色谐振晶带，位置与站立骨牌一致
	var trim := MeshInstance3D.new()
	var tbox := BoxMesh.new()
	tbox.size = Vector3(0.22, DOMINO_WIDTH + 0.04, DOMINO_DEPTH + 0.04)
	trim.mesh = tbox
	trim.position = Vector3(0.92, 0.0, 0.0)
	if _resonance_line_mat != null:
		trim.set_surface_override_material(0, _resonance_line_mat)
	bm.add_child(trim)
	bridge_root.add_child(bnode)
	_dropped_intact_beams.append({
		"x": clamped_x,
		"node": bnode,
		"hp": 2,
	})
	return _dropped_intact_beams.size() - 1


## 玩家趁机打击地上完好掉落的备梁（1 下 X/J 打成 CRACKED 裂梁）
func damage_dropped_intact_near(world_x: float, radius: float, source: StringName = &"whip") -> int:
	var hit_count: int = 0
	var i: int = _dropped_intact_beams.size() - 1
	while i >= 0:
		var rec: Dictionary = _dropped_intact_beams[i]
		var bx: float = float(rec.get("x", 0.0))
		if absf(bx - world_x) <= radius:
			hit_count += 1
			rec["hp"] = int(rec.get("hp", 2)) - 2
			if int(rec["hp"]) <= 0:
				var bn := rec.get("node") as Node
				if bn != null and is_instance_valid(bn):
					bn.queue_free()
				_dropped_intact_beams.remove_at(i)
				_spawn_cracked_floor_beam(bx, true)
				_spawn_spark_burst(Vector3(bx, 0.42, 0.55), Color(1.0, 0.66, 0.22), 10)
				_show_toast("击裂掉落备梁(%s)！再打 1 下彻底粉碎 -1 灯" % String(source), Color(1.0, 0.78, 0.28))
				if audio_chime != null:
					audio_chime.play_iron_clang()
		i -= 1
	return hit_count


func _spawn_cracked_floor_beam(world_x: float, touched_by_player: bool = false) -> int:
	var clamped_x: float = clampf(world_x, -10.8, 10.6)
	var bnode := Node3D.new()
	bnode.name = "CrackedFloorBeam"
	bnode.position = Vector3(clamped_x, DOMINO_WIDTH * 0.5, 0.15)
	bnode.set_meta("last_touched_by_player", touched_by_player)
	var bm := MeshInstance3D.new()
	var box := BoxMesh.new()
	# 与站立骨牌完全一致的尺寸（2.55 × 0.56 × 0.72 横卧）
	box.size = Vector3(DOMINO_HEIGHT, DOMINO_WIDTH, DOMINO_DEPTH)
	bm.mesh = box
	bm.rotation.z = randf_range(-0.06, 0.06)
	bm.set_surface_override_material(0, _cracked_mat)
	bnode.add_child(bm)
	bridge_root.add_child(bnode)
	_cracked_beams.append({
		"x": clamped_x,
		"node": bnode,
		"last_touched_by_player": touched_by_player,
	})
	return _cracked_beams.size() - 1


## 伤害立梁（绝不直接扣断料灯，跌破 0 HP 后转为躺地 CRACKED！）
func damage_standing_beam(slot_idx: int, source: StringName = &"whip") -> String:
	if slot_idx < 0 or slot_idx >= SLOT_COUNT:
		return "none"
	if ending_type != "":
		return "none"
	# LT/Q 大招不可一击拆锁紧套筒或拉释放栓！
	if source in [&"ultimate_shockwave", &"ultimate_cannon", &"ultimate_meteor"]:
		return "immune"
	if _slot_cooldowns[slot_idx] > 0.0:
		return "cooldown"
	var st: int = _slot_states[slot_idx]
	if st == SlotState.EMPTY:
		return "empty"

	if source == &"iron_jet":
		if st != SlotState.STANDING_LOCKED:
			return "ignored"
		_slot_states[slot_idx] = SlotState.STANDING_UNSLEEVED
		_slot_hp[slot_idx] = STANDING_UNSLEEVED_HP
		_slot_cooldowns[slot_idx] = BEAM_HIT_COOLDOWN
		_update_slot_visual(slot_idx)
		_spawn_spark_burst(Vector3(_slot_x[slot_idx], 1.25, 0.5), Color(0.84, 0.92, 0.98), 10)
		_show_toast("铁球喷气震飞锁套！骨牌仍结实，再打 2 下落成裂梁", Color(1.0, 0.84, 0.34))
		if audio_chime != null:
			audio_chime.play_brass_band_snap()
		return "unsleeved"

	if st == SlotState.FALLEN:
		# 倒在地上的骨牌趁小弟还没扶起来可直接敲成裂梁！
		_slot_states[slot_idx] = SlotState.EMPTY
		_slot_hp[slot_idx] = 0
		_slot_lift_progress[slot_idx] = 0.0
		_slot_cooldowns[slot_idx] = BEAM_HIT_COOLDOWN
		_update_slot_visual(slot_idx)
		_spawn_cracked_floor_beam(_slot_x[slot_idx], true)
		_spawn_spark_burst(Vector3(_slot_x[slot_idx], 0.65, 0.5), Color(1.0, 0.62, 0.18), 12)
		if audio_chime != null:
			audio_chime.play_iron_clang()
		return "cracked"

	if source == &"mag_clamp_snap":
		# 磁钳弹反震断固定 1 根立梁 → 直接转为 CRACKED（仍计入 live_beams！）
		_slot_states[slot_idx] = SlotState.EMPTY
		_slot_hp[slot_idx] = 0
		_slot_lift_progress[slot_idx] = 0.0
		_slot_repair_progress[slot_idx] = 0.0
		_slot_cooldowns[slot_idx] = BEAM_HIT_COOLDOWN
		_update_slot_visual(slot_idx)
		_spawn_cracked_floor_beam(_slot_x[slot_idx], true)
		_spawn_spark_burst(Vector3(_slot_x[slot_idx], 1.0, 0.5), Color(1.0, 0.62, 0.18), 14)
		return "cracked"

	# 普通 X/J 鞭击：8 -> 6 -> 4（去套筒）-> 2 -> 0（CRACKED），更结实！
	_slot_cooldowns[slot_idx] = BEAM_HIT_COOLDOWN
	_slot_repair_progress[slot_idx] = 0.0
	_slot_hp[slot_idx] -= 2
	if _slot_hp[slot_idx] <= 0:
		_slot_states[slot_idx] = SlotState.EMPTY
		_slot_hp[slot_idx] = 0
		_update_slot_visual(slot_idx)
		_spawn_cracked_floor_beam(_slot_x[slot_idx], true)
		_spawn_spark_burst(Vector3(_slot_x[slot_idx], 0.9, 0.5), Color(1.0, 0.62, 0.18), 12)
		if audio_chime != null:
			audio_chime.play_iron_clang()
		if _alarm_slot_idx == slot_idx and bell_alarm_active:
			cancel_bell_alarm(&"whip_beam")
		return "cracked"
	elif st == SlotState.STANDING_LOCKED and _slot_hp[slot_idx] <= STANDING_UNSLEEVED_HP:
		_slot_states[slot_idx] = SlotState.STANDING_UNSLEEVED
		_update_slot_visual(slot_idx)
		_spawn_spark_burst(Vector3(_slot_x[slot_idx], 1.3, 0.5), Color(1.0, 0.86, 0.32), 8)
		if audio_chime != null:
			audio_chime.play_brass_band_snap()
		return "unsleeved"
	else:
		_update_slot_visual(slot_idx)
		_spawn_spark_burst(Vector3(_slot_x[slot_idx], 1.3, 0.5), Color(0.84, 0.90, 0.96), 6)
		if audio_chime != null:
			audio_chime.play_iron_clang()
		return "damaged"


## 永久粉碎 1 根躺地 CRACKED 梁（唯一会扣断料灯的入口！）
func shatter_cracked_beam(cracked_idx: int, source: StringName = &"whip") -> bool:
	if ending_type != "" or cracked_idx < 0 or cracked_idx >= _cracked_beams.size():
		return false
	var rec: Dictionary = _cracked_beams[cracked_idx]
	_cracked_beams.remove_at(cracked_idx)
	var bnode := rec.get("node") as Node3D
	var bx: float = float(rec.get("x", 0.0))
	if bnode != null and is_instance_valid(bnode):
		bnode.queue_free()

	destroyed_beams += 1
	_recompute_inventory_metrics()
	_spawn_spark_burst(Vector3(bx, 0.35, 0.55), Color(1.0, 0.52, 0.12), 16)
	_spawn_world_popup("断料 -1灯 (%s)" % String(source), Color(1.0, 0.72, 0.24), Vector3(bx, 1.8, 0.65))
	if audio_chime != null:
		audio_chime.play_porcelain_shatter()
	_on_camera_shake(0.24, 0.14)

	# 断料灯 <= 3（已毁 >= 4 根）同步触发 P2！
	if bulbs_left <= 3 and boss != null and boss.phase == 1 and not boss.is_defeated and not boss.npc_mode:
		boss.enter_phase_2()

	if live_beams <= WIN_SABOTAGE_LIVE_BEAMS:
		evaluate_dual_ending()
	return true


func try_shatter_cracked_near(world_x: float, radius: float, source: StringName) -> int:
	var count: int = 0
	var i: int = _cracked_beams.size() - 1
	while i >= 0:
		var bx: float = float(_cracked_beams[i].get("x", 0.0))
		if absf(bx - world_x) <= radius:
			if shatter_cracked_beam(i, source):
				count += 1
		i -= 1
	return count


## 备梁架释放栓（Critics R2 补丁 #2A：每阶段限 1 次、总计限 2 次，每次仅掉 1 根 CRACKED + 触发 RALLY_WHISTLE！）
func pull_rack_release_bolt(source: StringName = &"whip") -> bool:
	if ending_type != "":
		return false
	if source in [&"ultimate_shockwave", &"ultimate_cannon", &"ultimate_meteor"]:
		return false
	if not bolt_pull_available or bolt_pulls_used >= MAX_BOLT_PULLS or rack_spare_count <= 0:
		return false
	bolt_pulls_used += 1
	bolt_pull_available = false
	rack_spare_count -= 1
	_spawn_cracked_floor_beam(-10.2, true)
	_refresh_rack_visuals()
	_spawn_spark_burst(RELEASE_BOLT_POS, Color(1.0, 0.50, 0.16), 14)
	if audio_chime != null:
		audio_chime.play_brass_band_snap()
	if boss != null and not boss.is_defeated and not boss.npc_mode:
		boss.trigger_rally_whistle()
	return true


## 填充 1 个空槽（小工或 Boss 焊接调用；若填满 12 槽则启动 2.7s 急铃倒计时！）
func fill_slot_from_spare(slot_idx: int, use_source: String = "auto") -> bool:
	if ending_type != "" or slot_idx < 0 or slot_idx >= SLOT_COUNT:
		return false
	if _slot_states[slot_idx] != SlotState.EMPTY:
		return false
	var took_beam: bool = false
	if use_source == "carried":
		took_beam = true
	elif not _dropped_intact_beams.is_empty():
		var rec_d: Dictionary = _dropped_intact_beams.pop_back()
		var nd := rec_d.get("node") as Node
		if nd != null and is_instance_valid(nd):
			nd.queue_free()
		took_beam = true
	elif rack_spare_count > 0:
		rack_spare_count -= 1
		took_beam = true
		_refresh_rack_visuals()
	elif not _cracked_beams.is_empty():
		var rec: Dictionary = _cracked_beams.pop_back()
		var n := rec.get("node") as Node
		if n != null and is_instance_valid(n):
			n.queue_free()
		took_beam = true
	if not took_beam:
		return false

	_slot_states[slot_idx] = SlotState.STANDING_LOCKED
	_slot_hp[slot_idx] = STANDING_LOCKED_HP
	_slot_cooldowns[slot_idx] = 0.0
	_slot_lift_progress[slot_idx] = 1.0
	_slot_repair_progress[slot_idx] = 0.0
	_update_slot_visual(slot_idx)
	if get_standing_count() >= SLOT_COUNT and not bell_alarm_active:
		trigger_bell_alarm(slot_idx)
	return true


# ── 2.7s 右侧紧急警铃与敲锤（最多 3 次 → 玩家败北重打）──

func trigger_bell_alarm(new_slot_idx: int) -> void:
	if ending_type != "":
		return
	bell_alarm_active = true
	bell_alarm_timer = ALARM_DURATION
	_alarm_slot_idx = new_slot_idx
	if _alarm_ring_mesh != null:
		_alarm_ring_mesh.visible = true
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()
	_show_toast("12 槽满！2.7s 急铃报警！打断监工或震铃弹出裂梁（不扣灯）！", Color(1.0, 0.34, 0.22))


func cancel_bell_alarm(source: StringName = &"interrupt") -> bool:
	if not bell_alarm_active:
		return false
	bell_alarm_active = false
	bell_alarm_timer = 0.0
	if _alarm_ring_mesh != null:
		_alarm_ring_mesh.visible = false

	# 把新装上的那根梁弹落为 CRACKED（绝对不扣永久断料灯！）
	var pop_idx: int = _alarm_slot_idx
	_alarm_slot_idx = -1
	if pop_idx < 0 or pop_idx >= SLOT_COUNT or _slot_states[pop_idx] == SlotState.EMPTY:
		for i in range(SLOT_COUNT - 1, -1, -1):
			if _slot_states[i] != SlotState.EMPTY:
				pop_idx = i
				break
	if pop_idx >= 0 and _slot_states[pop_idx] != SlotState.EMPTY:
		_slot_states[pop_idx] = SlotState.EMPTY
		_slot_hp[pop_idx] = 0
		_slot_lift_progress[pop_idx] = 0.0
		_slot_repair_progress[pop_idx] = 0.0
		_update_slot_visual(pop_idx)
		_spawn_cracked_floor_beam(_slot_x[pop_idx], true)

	if boss != null and not boss.is_defeated and not boss.npc_mode:
		boss.apply_stun(1.3, Vector3.ZERO)
		boss.pop_foreman_cap(1.0)
	_show_toast("打断急铃(%s)！梁弹为裂梁不扣灯，监工晕 1.3s！" % String(source), Color(0.46, 0.98, 0.84))
	return true


func _tick_bell_swing(delta: float) -> void:
	if _bell_pivot == null:
		return
	var spring_acc: float = -28.0 * _bell_swing_angle - 4.2 * _bell_swing_vel
	_bell_swing_vel += spring_acc * delta
	_bell_swing_angle += _bell_swing_vel * delta
	_bell_pivot.rotation.z = _bell_swing_angle


func _tick_bell_alarm(delta: float) -> void:
	if not bell_alarm_active:
		return
	bell_alarm_timer = maxf(0.0, bell_alarm_timer - delta)
	_bell_swing_vel += sin(_anim_time * 32.0) * 18.0 * delta
	if _alarm_ring_mesh != null:
		var ratio: float = clampf(bell_alarm_timer / ALARM_DURATION, 0.15, 1.0)
		_alarm_ring_mesh.scale = Vector3(ratio, ratio, 1.0)
	if bell_alarm_timer <= 0.0:
		bell_alarm_active = false
		_alarm_slot_idx = -1
		if _alarm_ring_mesh != null:
			_alarm_ring_mesh.visible = false
		_start_hammer_slam()


func _start_hammer_slam() -> void:
	_hammer_anim_active = true
	_hammer_anim_phase = 0
	_hammer_anim_timer = 0.16 if (boss != null and boss.phase >= 2) else 0.24
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()


func _tick_hammer_animation(delta: float) -> void:
	if not _hammer_anim_active or _hammer_node == null:
		return
	_hammer_anim_timer -= delta
	var retract_dur: float = 0.55 if (boss != null and boss.phase >= 2) else 0.85
	match _hammer_anim_phase:
		0:
			var frac: float = clampf(1.0 - _hammer_anim_timer / 0.24, 0.0, 1.0)
			# 0.0g 下液压导轨匀速直线推进；有重力下钢缆加速砸落
			var eased: float = frac if hammer_on_rail else (frac * frac)
			_hammer_node.position.y = lerpf(HAMMER_HOME_Y, HAMMER_SLAM_Y, eased)
			if _hammer_anim_timer <= 0.0:
				_hammer_node.position.y = HAMMER_SLAM_Y
				_resolve_hammer_topple()
				_hammer_anim_phase = 1
				_hammer_anim_timer = 0.35
		1:
			if _hammer_anim_timer <= 0.0:
				_hammer_anim_phase = 2
				_hammer_anim_timer = retract_dur
		2:
			var f2: float = clampf(1.0 - _hammer_anim_timer / retract_dur, 0.0, 1.0)
			_hammer_node.position.y = lerpf(HAMMER_SLAM_Y, HAMMER_HOME_Y, f2)
			if _hammer_anim_timer <= 0.0:
				_hammer_node.position.y = HAMMER_HOME_Y
				_hammer_anim_active = false


func _resolve_hammer_topple() -> void:
	topples_completed += 1
	_bell_swing_vel = 14.0
	_spawn_spark_burst(BELL_POS, Color(1.0, 0.84, 0.24), 20)
	_on_camera_shake(0.55, 0.32)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()

	# 启动真实骨牌连锁倾倒动画（从右向左 11 -> 0 逐块撞击放大共振！）
	_start_domino_cascade(topples_completed < MAX_TOPPLES)
	# 触发大范围骨牌共振波，震撼全桥并短暂定身玩家
	_fire_resonance_shockwave()

	if topples_completed >= MAX_TOPPLES:
		ending_type = "lose"
		_lose_restart_timer = 3.2
		if ending_banner != null and banner_text != null:
			ending_banner.visible = true
			banner_text.text = "谐振骨牌连锁倒塌 3 / 3！全桥共振锁死，无损重开中（按 R 立即重打）"
		ending_resolved.emit("lose")
		return

	_show_toast("重锤推倒谐振骨牌 (%d / 3)！连锁撞击触发全桥共振定身！" % topples_completed, Color(1.0, 0.56, 0.26))


func _start_domino_cascade(reopen_after: bool) -> void:
	_cascade_order.clear()
	_cascade_triggered.clear()
	_cascade_angles.clear()
	# 从靠近右侧配重锤的一端向左（11 -> 0）收集所有在槽立梁依次推倒
	for i in range(SLOT_COUNT - 1, -1, -1):
		if _slot_states[i] != SlotState.EMPTY:
			_cascade_order.append(i)
			_cascade_triggered.append(false)
			_cascade_angles.append(0.0)
	cascade_active = not _cascade_order.is_empty()
	last_cascade_fallen_count = _cascade_order.size()
	_cascade_elapsed = 0.0
	_cascade_reopen_after = reopen_after
	_cascade_wave_fired = false
	_cascade_reset_timer = 0.0
	if _resonance_line_mat != null:
		_resonance_line_mat.emission_energy_multiplier = 2.8


func _tick_domino_cascade(delta: float) -> void:
	if not cascade_active:
		return
	_cascade_elapsed += delta
	var all_fallen: bool = true
	var n: int = _cascade_order.size()
	for k in range(n):
		var slot_idx: int = _cascade_order[k]
		var trigger_time: float = float(k) * DOMINO_CASCADE_STEP
		if _cascade_elapsed >= trigger_time:
			if not _cascade_triggered[k]:
				_cascade_triggered[k] = true
				# 每次骨牌撞击亮起谐振铜晶闪光 + 火花 + 碰撞音效
				var mat: StandardMaterial3D = _slot_mats[slot_idx]
				mat.albedo_color = Color(1.0, 0.90, 0.42)
				mat.emission_enabled = true
				mat.emission = Color(0.42, 0.96, 1.0)
				mat.emission_energy_multiplier = 2.4 + float(k) * 0.14
				var hit_pos := Vector3(_slot_x[slot_idx], 1.25, 0.45)
				_spawn_spark_burst(hit_pos, Color(1.0, 0.84, 0.32), 6)
				if audio_chime != null and (k % 2 == 0 or k == n - 1):
					audio_chime.play_brass_band_snap()
			# 从根部向左 (+Z 方向倾倒) 平滑倒下，末尾一块倒平到 1.48 rad，其余压在前一块上 (~1.26 rad)
			var target_angle: float = 1.48 if k == (n - 1) else 1.26
			var prog: float = clampf((_cascade_elapsed - trigger_time) / DOMINO_FALL_DURATION, 0.0, 1.0)
			# 加速倾倒曲线（二次方模拟重力加速拍下）
			var eased: float = prog * prog
			_cascade_angles[k] = lerpf(0.0, target_angle, eased)
			if slot_idx < _slot_pivots.size():
				_slot_pivots[slot_idx].rotation.z = _cascade_angles[k]
			if prog < 1.0:
				all_fallen = false
		else:
			all_fallen = false

	if all_fallen:
		if not _cascade_wave_fired:
			_cascade_wave_fired = true
			_spawn_world_popup("谐振脉冲 · 共振定身!", Color(1.0, 0.82, 0.24), Vector3(0.0, 3.6, 0.9))
		if not _cascade_reopen_after:
			# 3/3 败北结局：保持全部骨牌倒塌画面供玩家直观看到
			cascade_active = false
			return
		_cascade_reset_timer += delta
		if _cascade_reset_timer >= DOMINO_HOLD_AFTER_FALL:
			_finish_domino_cascade_and_reopen()


func _finish_domino_cascade_and_reopen() -> void:
	cascade_active = false
	if _resonance_line_mat != null:
		_resonance_line_mat.emission_energy_multiplier = 0.65
	# 绝不魔法般自动站起！所有倒下的骨牌进入 FALLEN 状态，等待小弟赶去逐根耗时扶起！
	var n: int = _cascade_order.size()
	for k in range(n):
		var sidx: int = _cascade_order[k]
		if _slot_states[sidx] != SlotState.EMPTY:
			_slot_states[sidx] = SlotState.FALLEN
			_slot_lift_progress[sidx] = 0.0
			_slot_fallen_angles[sidx] = 1.48 if k == (n - 1) else 1.26
	# 短暂重置：抽回 2 根倒地骨牌回备架保持 18 梁绝对守恒
	var reopened: int = 0
	for idx in [11, 6, 3, 9]:
		if reopened >= 2:
			break
		if _slot_states[idx] != SlotState.EMPTY:
			_slot_states[idx] = SlotState.EMPTY
			_slot_hp[idx] = 0
			_slot_lift_progress[idx] = 0.0
			rack_spare_count += 1
			reopened += 1
	for i in range(SLOT_COUNT):
		_update_slot_visual(i)
	_refresh_rack_visuals()
	# 立刻招呼小弟们赶快去扶骨牌！
	for m in _minions:
		if int(m["state"]) in [MinionState.FETCH_SPARE] and not bool(m.get("carrying", false)):
			var fslot: int = _pick_fallen_slot_near(float(m["x"]))
			if fslot >= 0:
				m["target_slot"] = fslot
				m["state"] = MinionState.LIFT_FALLEN
	_show_toast("骨牌全倒！小弟们正在赶去逐根扶起（扶起需时间，趁现在击退或打碎！）", Color(1.0, 0.72, 0.30))


func _fire_resonance_shockwave() -> void:
	_resonance_wave_timer = _resonance_wave_duration
	if _resonance_wave_mesh != null:
		_resonance_wave_mesh.visible = true
		_resonance_wave_mesh.scale = Vector3(1.0, 1.0, 1.0)
	if player != null and is_instance_valid(player):
		var in_range_x: bool = absf(player.global_position.x) <= RESONANCE_WAVE_RADIUS_X
		var in_range_y: bool = player.global_position.y <= RESONANCE_WAVE_MAX_Y
		if in_range_x and in_range_y:
			resonance_stun_triggers += 1
			player.apply_resonance_stun(RESONANCE_STUN_DURATION, "骨牌共振定身")


func _tick_resonance_wave_visual(delta: float) -> void:
	if _resonance_wave_timer <= 0.0 or _resonance_wave_mesh == null:
		return
	_resonance_wave_timer = maxf(0.0, _resonance_wave_timer - delta)
	var frac: float = 1.0 - (_resonance_wave_timer / maxf(0.01, _resonance_wave_duration))
	var sc: float = lerpf(1.2, 18.5, frac)
	_resonance_wave_mesh.scale = Vector3(sc, sc, 1.0)
	if _resonance_wave_mat != null:
		_resonance_wave_mat.albedo_color = Color(1.0, 0.78, 0.24, lerpf(0.85, 0.0, frac))
	if _resonance_wave_timer <= 0.0:
		_resonance_wave_mesh.visible = false


func get_slot_pivot_angle(slot_idx: int) -> float:
	if slot_idx < 0 or slot_idx >= _slot_pivots.size():
		return 0.0
	return _slot_pivots[slot_idx].rotation.z


# ── 修补小工（圆桶身材 + 稳戴黄铜安全帽）──

func spawn_minion(from_vent: bool = true) -> void:
	if ending_type != "":
		return
	var node := Node3D.new()
	node.name = "RepairMinion_%d" % _minions.size()
	var start_x: float = -10.8 if from_vent else randf_range(-9.5, -2.5)
	var start_y: float = 0.0
	node.position = Vector3(start_x, start_y, 0.20)
	minions_root.add_child(node)

	# 圆桶金属机身 + 稳戴黄铜小安全帽
	var body := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.36
	bm.bottom_radius = 0.40
	bm.height = 0.86
	body.mesh = bm
	body.position = Vector3(0.0, 0.48, 0.0)
	body.set_surface_override_material(0, _teal_iron_mat)
	node.add_child(body)

	var hat := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.38
	hm.height = 0.46
	hat.mesh = hm
	hat.position = Vector3(0.0, 0.96, 0.0)
	hat.scale = Vector3(1.12, 0.72, 1.05)
	hat.set_surface_override_material(0, _brass_mat)
	node.add_child(hat)

	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.82, 0.30)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.72, 0.18)
	lamp_mat.emission_energy_multiplier = 2.0
	var lamp := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.11
	lm.height = 0.22
	lamp.mesh = lm
	lamp.position = Vector3(0.0, 0.62, 0.36)
	lamp.set_surface_override_material(0, lamp_mat)
	node.add_child(lamp)

	var beam_carry := MeshInstance3D.new()
	var bcm := BoxMesh.new()
	bcm.size = Vector3(DOMINO_HEIGHT, DOMINO_WIDTH, DOMINO_DEPTH)
	beam_carry.mesh = bcm
	beam_carry.position = Vector3(0.0, 1.48, 0.0)
	beam_carry.set_surface_override_material(0, _brass_mat)
	beam_carry.visible = false
	node.add_child(beam_carry)

	_minions.append({
		"node": node,
		"beam_mesh": beam_carry,
		"lamp_mat": lamp_mat,
		"state": MinionState.FETCH_SPARE,
		"hp": MINION_MAX_HP,
		"x": start_x,
		"y": start_y,
		"carrying": false,
		"target_slot": -1,
		"timer": 0.0,
	})


func _pick_fallen_slot_near(x_pos: float) -> int:
	var best_idx: int = -1
	var best_d: float = 999.0
	for i in range(SLOT_COUNT):
		if _slot_states[i] == SlotState.FALLEN:
			var d: float = absf(_slot_x[i] - x_pos)
			if d < best_d:
				best_d = d
				best_idx = i
	return best_idx


func _pick_damaged_slot_near(x_pos: float) -> int:
	var best_idx: int = -1
	var best_d: float = 999.0
	for i in range(SLOT_COUNT):
		if (_slot_states[i] == SlotState.STANDING_LOCKED or _slot_states[i] == SlotState.STANDING_UNSLEEVED) and _slot_hp[i] < STANDING_LOCKED_HP:
			var d: float = absf(_slot_x[i] - x_pos)
			if d < best_d:
				best_d = d
				best_idx = i
	return best_idx


func _pick_empty_slot_near(x_pos: float) -> int:
	var best_idx: int = -1
	var best_d: float = 999.0
	for i in range(SLOT_COUNT):
		if _slot_states[i] == SlotState.EMPTY:
			var d: float = absf(_slot_x[i] - x_pos)
			if d < best_d:
				best_d = d
				best_idx = i
	return best_idx


## 攻击小弟（血脆：1 下 X/J 直接打掉，掉落手里背的梁为 CRACKED，稍后无限刷新！）
func damage_minion_near(world_x: float, radius: float, dmg: int = 2) -> int:
	var hit_count: int = 0
	var i: int = _minions.size() - 1
	while i >= 0:
		var m: Dictionary = _minions[i]
		if int(m["state"]) in [MinionState.HIDE_PEEK, MinionState.CHEER_IDLE]:
			i -= 1
			continue
		if absf(float(m["x"]) - world_x) <= radius:
			hit_count += 1
			m["hp"] = int(m.get("hp", MINION_MAX_HP)) - dmg
			if int(m["hp"]) <= 0:
				var mx: float = float(m["x"])
				if bool(m["carrying"]):
					m["carrying"] = false
					(m["beam_mesh"] as MeshInstance3D).visible = false
					_spawn_dropped_intact_beam(mx)
					_show_toast("击退运梁小工！备梁完好掉落（趁机打碎，否则小弟会捡回去用！）", Color(1.0, 0.84, 0.34))
				else:
					_spawn_spark_burst(Vector3(mx, 0.55, 0.45), Color(0.56, 0.94, 0.98), 8)
				var mn := m.get("node") as Node
				if mn != null and is_instance_valid(mn):
					mn.queue_free()
				_minions.remove_at(i)
				minions_defeated_count += 1
				if audio_chime != null:
					audio_chime.play_porcelain_shatter()
			else:
				m["state"] = MinionState.STUNNED
				m["timer"] = 1.2
		i -= 1
	return hit_count


func interrupt_minion_near(world_x: float, radius: float) -> int:
	return damage_minion_near(world_x, radius, 2)


func _tick_minions(delta: float) -> void:
	for idx in range(_minions.size()):
		var m: Dictionary = _minions[idx]
		var node := m["node"] as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var st: int = int(m["state"])
		if st == MinionState.HIDE_PEEK:
			var vp: Vector3 = VENT_LEFT_POS if (idx % 2 == 0) else VENT_RIGHT_POS
			node.position = node.position.lerp(vp + Vector3(0.0, -0.35 + sin(_anim_time * 2.5 + idx) * 0.08, 0.55), minf(1.0, delta * 4.0))
			continue
		if st == MinionState.CHEER_IDLE:
			node.position.y = absf(sin(_anim_time * 3.8 + idx)) * 0.14
			continue
		if st == MinionState.STUNNED:
			m["timer"] = float(m["timer"]) - delta
			if float(m["timer"]) <= 0.0:
				m["state"] = MinionState.FETCH_SPARE
			continue

		var spd: float = 2.6 if (boss != null and boss.phase == 2) else 2.0
		# 只要桥上有倒下的骨牌，空手小弟优先赶过去扶起来；其次去修理被打伤的骨牌！
		if st == MinionState.FETCH_SPARE and not bool(m.get("carrying", false)):
			if get_fallen_count() > 0:
				var urgent_slot: int = _pick_fallen_slot_near(float(m["x"]))
				if urgent_slot >= 0:
					m["target_slot"] = urgent_slot
					m["state"] = MinionState.LIFT_FALLEN
					st = MinionState.LIFT_FALLEN
			else:
				var dmg_slot: int = _pick_damaged_slot_near(float(m["x"]))
				if dmg_slot >= 0:
					m["target_slot"] = dmg_slot
					m["state"] = MinionState.REPAIR_DAMAGED
					st = MinionState.REPAIR_DAMAGED

		if st == MinionState.REPAIR_DAMAGED:
			var rslot: int = int(m["target_slot"])
			if rslot < 0 or _slot_states[rslot] == SlotState.EMPTY or _slot_states[rslot] == SlotState.FALLEN or _slot_hp[rslot] >= STANDING_LOCKED_HP:
				rslot = _pick_damaged_slot_near(float(m["x"]))
				m["target_slot"] = rslot
			if rslot < 0:
				m["state"] = MinionState.FETCH_SPARE
			else:
				var rx: float = _slot_x[rslot]
				var dx_r: float = rx - float(m["x"])
				var rep_spd: float = 3.6 if (boss != null and boss.phase == 2) else 2.9
				if absf(dx_r) > 0.48:
					m["x"] = float(m["x"]) + signf(dx_r) * rep_spd * delta
					node.position = Vector3(float(m["x"]), 0.0, 0.22)
				else:
					_slot_repair_progress[rslot] = minf(1.0, _slot_repair_progress[rslot] + delta / MINION_REPAIR_DURATION)
					_update_slot_visual(rslot)
					node.position = Vector3(float(m["x"]), absf(sin(_anim_time * 14.0 + idx)) * 0.07, 0.22)
					if _slot_repair_progress[rslot] >= 1.0:
						_slot_states[rslot] = SlotState.STANDING_LOCKED
						_slot_hp[rslot] = STANDING_LOCKED_HP
						_slot_repair_progress[rslot] = 0.0
						_slot_cooldowns[rslot] = 0.0
						_update_slot_visual(rslot)
						_spawn_spark_burst(Vector3(rx, 1.25, 0.50), Color(1.0, 0.86, 0.34), 8)
						_show_toast("小弟修好了一根骨牌！锁套与耐久已复原，需重新攻打！", Color(1.0, 0.72, 0.28))
						m["state"] = MinionState.FETCH_SPARE
			continue

		if st == MinionState.LIFT_FALLEN:
			var lslot: int = int(m["target_slot"])
			if lslot < 0 or _slot_states[lslot] != SlotState.FALLEN:
				lslot = _pick_fallen_slot_near(float(m["x"]))
				m["target_slot"] = lslot
			if lslot < 0:
				m["state"] = MinionState.FETCH_SPARE
			else:
				var lx: float = _slot_x[lslot]
				var dx_l: float = lx - float(m["x"])
				var rush_spd: float = 4.0 if (boss != null and boss.phase == 2) else 3.2
				if absf(dx_l) > 0.42:
					m["x"] = float(m["x"]) + signf(dx_l) * rush_spd * delta
					node.position = Vector3(float(m["x"]), 0.0, 0.22)
				else:
					# 花费真实时间慢慢把倒地的骨牌抬立起来
					_slot_lift_progress[lslot] = minf(1.0, _slot_lift_progress[lslot] + delta / MINION_LIFT_DURATION)
					_update_slot_visual(lslot)
					node.position = Vector3(float(m["x"]), absf(sin(_anim_time * 12.0 + idx)) * 0.08, 0.22)
					if _slot_lift_progress[lslot] >= 1.0:
						_slot_states[lslot] = SlotState.STANDING_LOCKED
						_slot_hp[lslot] = STANDING_LOCKED_HP
						_slot_cooldowns[lslot] = 0.0
						_update_slot_visual(lslot)
						_spawn_spark_burst(Vector3(lx, 1.15, 0.45), Color(0.46, 0.96, 0.92), 6)
						if get_standing_count() >= SLOT_COUNT and not bell_alarm_active:
							trigger_bell_alarm(lslot)
						var next_fallen: int = _pick_fallen_slot_near(float(m["x"]))
						if next_fallen >= 0:
							m["target_slot"] = next_fallen
						else:
							m["state"] = MinionState.FETCH_SPARE
			continue

		if st == MinionState.FETCH_SPARE:
			var target_dropped_idx: int = -1
			var fetch_x: float = -11.4
			if not _dropped_intact_beams.is_empty():
				var best_dd: float = 999.0
				for di in range(_dropped_intact_beams.size()):
					var dd: float = absf(float(_dropped_intact_beams[di].get("x", 0.0)) - float(m["x"]))
					if dd < best_dd:
						best_dd = dd
						target_dropped_idx = di
						fetch_x = float(_dropped_intact_beams[di].get("x", 0.0))
			elif rack_spare_count <= 0 and not _cracked_beams.is_empty():
				fetch_x = float(_cracked_beams[0].get("x", -11.4))
			var dx: float = fetch_x - float(m["x"])
			if absf(dx) > 0.35:
				m["x"] = float(m["x"]) + signf(dx) * spd * delta
			else:
				if target_dropped_idx >= 0 and target_dropped_idx < _dropped_intact_beams.size():
					var rec_d: Dictionary = _dropped_intact_beams[target_dropped_idx]
					var dn := rec_d.get("node") as Node
					if dn != null and is_instance_valid(dn):
						dn.queue_free()
					_dropped_intact_beams.remove_at(target_dropped_idx)
					m["carrying"] = true
					(m["beam_mesh"] as MeshInstance3D).visible = true
					m["target_slot"] = _pick_empty_slot_near(float(m["x"]))
					m["state"] = MinionState.CARRY_TO_SLOT
				elif rack_spare_count > 0:
					rack_spare_count -= 1
					_refresh_rack_visuals()
					m["carrying"] = true
					(m["beam_mesh"] as MeshInstance3D).visible = true
					m["target_slot"] = _pick_empty_slot_near(float(m["x"]))
					m["state"] = MinionState.CARRY_TO_SLOT
				elif not _cracked_beams.is_empty():
					var rec: Dictionary = _cracked_beams.pop_front()
					var cn := rec.get("node") as Node
					if cn != null and is_instance_valid(cn):
						cn.queue_free()
					m["carrying"] = true
					(m["beam_mesh"] as MeshInstance3D).visible = true
					m["target_slot"] = _pick_empty_slot_near(float(m["x"]))
					m["state"] = MinionState.CARRY_TO_SLOT
		elif st == MinionState.CARRY_TO_SLOT:
			var tslot: int = int(m["target_slot"])
			if tslot < 0 or _slot_states[tslot] != SlotState.EMPTY:
				tslot = _pick_empty_slot_near(float(m["x"]))
				m["target_slot"] = tslot
			if tslot < 0:
				# 槽全满则留在旁边等待
				pass
			else:
				var tx: float = _slot_x[tslot]
				var dx2: float = tx - float(m["x"])
				if absf(dx2) > 0.30:
					m["x"] = float(m["x"]) + signf(dx2) * (spd * 0.85) * delta
				else:
					m["carrying"] = false
					(m["beam_mesh"] as MeshInstance3D).visible = false
					fill_slot_from_spare(tslot, "carried")
					m["state"] = MinionState.FETCH_SPARE

		node.position = Vector3(float(m["x"]), 0.0, 0.22)


# ── 环境挂钩（D-85 / D-13 / D-79 / D-68）──

func set_chamber_gravity(g: float) -> void:
	chamber_gravity = maxf(0.0, g)
	if player != null:
		player.gravity_strength = chamber_gravity
	hammer_on_rail = chamber_gravity <= 0.001
	if _cable_group != null:
		_cable_group.visible = not hammer_on_rail
	if _hydraulic_rail_group != null:
		_hydraulic_rail_group.visible = hammer_on_rail


func is_hammer_on_rail() -> bool:
	return hammer_on_rail


func set_vacuum_mode(vac: bool) -> void:
	vacuum_mode = vac
	if player != null:
		player.in_vacuum = vac


func set_wind_vector(wind: Vector2) -> void:
	wind_vec = wind


func _on_player_chime_started() -> void:
	if _chime_cd > 0.0:
		return
	_chime_cd = 0.08
	if ending_type == "sabotage_spare":
		if absf(player.global_position.x - boss.global_position.x) <= 3.8:
			interact_with_boss_npc()
		return
	ring_chime_at_player()


## Y 钟声骨传导：真空中必须脚踩钢桥（is_on_floor）才生效！
func ring_chime_at_player() -> bool:
	if player == null:
		return false
	if vacuum_mode and not player.is_on_floor():
		_show_toast("真空中需脚踩钢桥才能骨传导敲钟！", Color(0.74, 0.86, 0.96))
		return false
	_bell_swing_vel = 6.5
	var shattered: int = try_shatter_cracked_near(player.global_position.x, 5.2, &"bell_chime")
	if bell_alarm_active and absf(player.global_position.x - BELL_POS.x) <= 6.8:
		cancel_bell_alarm(&"bell_chime")
	return shattered > 0 or (not vacuum_mode) or player.is_on_floor()


# ── 玩家交互：X/J 鞭击、B+RB 单冲限 1 套筒、B 铁球碾碎裂梁 ──

func _tick_slot_cooldowns(delta: float) -> void:
	for i in range(SLOT_COUNT):
		if _slot_cooldowns[i] > 0.0:
			_slot_cooldowns[i] = maxf(0.0, _slot_cooldowns[i] - delta)


func _tick_player_beam_interactions() -> void:
	if player == null or ending_type != "":
		return

	# Critic R2 补丁 #1：单次 B+RB 铁球喷气最多只能震飞 1 个锁紧套筒！
	var is_iron_jet_now: bool = (player.current_state == EevoPlayer.MoveState.IRON_JET)
	if not is_iron_jet_now:
		_iron_jet_popped_sleeve_this_pass = false
	elif not _iron_jet_popped_sleeve_this_pass:
		for i in range(SLOT_COUNT):
			if _slot_states[i] == SlotState.STANDING_LOCKED and _slot_cooldowns[i] <= 0.0:
				if absf(player.global_position.x - _slot_x[i]) <= 1.15 and player.global_position.y <= 3.0:
					if damage_standing_beam(i, &"iron_jet") == "unsleeved":
						_iron_jet_popped_sleeve_this_pass = true
						break

	# B 黑铁球滚过躺地 CRACKED 梁直接轻松碾碎；B+RB 铁球喷气也可撞裂地上完好掉落备梁
	if player.current_state == EevoPlayer.MoveState.IRON_BALL or is_iron_jet_now:
		try_shatter_cracked_near(player.global_position.x, 1.10, &"iron_roll")
		if is_iron_jet_now:
			damage_dropped_intact_near(player.global_position.x, 1.25, &"iron_jet")

	# 检测 X/J 鞭击边沿
	var cur_cd: float = float(player._attack_cooldown)
	var just_swung: bool = cur_cd > _prev_player_attack_cd + 0.05
	_prev_player_attack_cd = cur_cd
	if just_swung:
		var wc: Vector3 = player.global_position + Vector3(player.facing * 1.35, 0.25, 0.0)
		# 1. 拉左架释放栓
		if absf(wc.x - RELEASE_BOLT_POS.x) <= 2.1 and absf(wc.y - RELEASE_BOLT_POS.y) <= 2.1:
			if pull_rack_release_bolt(&"whip"):
				return
		# 2. 打断运梁小工
		interrupt_minion_near(wc.x, 1.65)
		# 3. 粉碎地上 CRACKED 梁（1 下即毁 -1 灯），以及趁机把完好掉落的备梁打成裂梁！
		try_shatter_cracked_near(wc.x, 1.55, &"whip")
		damage_dropped_intact_near(wc.x, 1.55, &"whip")
		# 4. 打击立梁
		for i in range(SLOT_COUNT):
			if _slot_states[i] != SlotState.EMPTY and _slot_cooldowns[i] <= 0.0:
				if absf(wc.x - _slot_x[i]) <= 1.30 and wc.y <= 3.2:
					damage_standing_beam(i, &"whip")
					break
		# 5. 若正在警铃倒计时且挥中急铃 → 取消警铃弹裂梁
		if bell_alarm_active and absf(wc.x - BELL_POS.x) <= 2.4:
			cancel_bell_alarm(&"whip_bell")


func _tick_hot_rivet_floor_cleanup() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		var proj := node as EnemyProjectile
		if proj == null or not is_instance_valid(proj) or proj.is_queued_for_deletion():
			continue
		if bool(proj.get_meta("is_hot_rivet", false)) or proj.is_player_reflected:
			if wind_vec.length_squared() > 0.01:
				proj.position += Vector3(wind_vec.x, wind_vec.y, 0.0) * get_physics_process_delta_time() * 0.15
			if proj.global_position.y <= 1.05:
				try_shatter_cracked_near(proj.global_position.x, 1.25, &"hot_rivet")


# ── Boss 回调 ──

func _sync_boss_weld_context() -> void:
	if boss == null:
		return
	var open_slots: Array[Dictionary] = []
	for i in range(SLOT_COUNT):
		if _slot_states[i] == SlotState.EMPTY:
			open_slots.append({"slot": i, "x": _slot_x[i]})
	boss.set_bridge_weld_context(open_slots, rack_spare_count > 0 or not _dropped_intact_beams.is_empty() or not _cracked_beams.is_empty(), bell_alarm_active)


func _on_boss_swing_hit_check(center: Vector3, half_extents: Vector2) -> void:
	if player == null or ending_type != "":
		return
	if absf(player.global_position.x - center.x) <= half_extents.x + 0.35 and absf(player.global_position.y - center.y) <= half_extents.y + 0.62:
		if player._parry_window_timer <= 0.0:
			var push_x: float = signf(player.global_position.x - boss.global_position.x)
			if absf(push_x) < 0.1:
				push_x = -1.0
			player.take_damage(1, Vector3(push_x, 0.45, 0.0), &"rivet_swing")


func _on_boss_steam_drop(boss_pos: Vector3, is_p2: bool) -> void:
	_spawn_spark_burst(boss_pos + Vector3(0.0, 0.25, 0.4), Color(0.86, 0.94, 1.0), 14)
	try_shatter_cracked_near(boss_pos.x, 4.8, &"steam_drop")
	if is_p2:
		_on_camera_shake(0.34, 0.20)


func _on_mag_clamp_slammed(impact_x: float, was_deflected: bool) -> void:
	_spawn_spark_burst(Vector3(impact_x, 0.4, 0.6), Color(1.0, 0.52, 0.18), 16)
	# 先清理地上已有的 CRACKED，再由 deflected 回调震断固定 1 根新立梁！
	try_shatter_cracked_near(impact_x, 2.8, &"mag_clamp_deflect" if was_deflected else &"mag_clamp_slam")


func _on_mag_clamp_deflected(boss_pos: Vector3, _dmg: int, _stun_sec: float) -> void:
	if bell_alarm_active:
		cancel_bell_alarm(&"mag_clamp_deflect")
	# Critic R2 补丁 #2A：固定震断距离 Boss 最近的 1 根立梁（绝不随机 1~2！）
	var best_idx: int = -1
	var best_d: float = 999.0
	for i in range(SLOT_COUNT):
		if _slot_states[i] != SlotState.EMPTY:
			var d: float = absf(_slot_x[i] - boss_pos.x)
			if d < best_d:
				best_d = d
				best_idx = i
	if best_idx >= 0:
		_slot_cooldowns[best_idx] = 0.0
		damage_standing_beam(best_idx, &"mag_clamp_snap")


func _on_repair_weld_completed(slot_idx: int) -> void:
	fill_slot_from_spare(slot_idx, "auto")


func _on_repair_weld_interrupted(slot_idx: int, boss_pos: Vector3) -> void:
	if bell_alarm_active:
		cancel_bell_alarm(&"weld_interrupt")
	elif slot_idx >= 0 and rack_spare_count > 0:
		# 打断半途焊梁：从备架掉 1 根到桥面成为 CRACKED（不扣灯！）
		rack_spare_count -= 1
		_refresh_rack_visuals()
		_spawn_cracked_floor_beam(boss_pos.x, true)


func _on_repair_weld_whiffed(boss_pos: Vector3) -> void:
	try_shatter_cracked_near(boss_pos.x, 3.4, &"weld_whiff")


func _on_rally_whistle_triggered() -> void:
	spawn_minion(true)
	spawn_minion(true)


func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	if bell_alarm_active and boss.stun_timer >= 1.0:
		cancel_bell_alarm(&"boss_stun")
	_refresh_boss_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase >= 2:
		if bolt_pulls_used < MAX_BOLT_PULLS:
			bolt_pull_available = true
		_refresh_rack_visuals()
	_refresh_boss_hud()


func _on_boss_hp_zero() -> void:
	# 延迟至本物理帧结尾统一判决，确保同帧双 KO 时 SABOTAGE_SPARE 稳赢！
	_pending_ending_check = true


# ── 双结局结算（含同帧双 KO 优先 SABOTAGE_SPARE + D-05 零错失）──

func evaluate_dual_ending() -> String:
	if ending_type != "":
		return ending_type
	if live_beams <= WIN_SABOTAGE_LIVE_BEAMS:
		_enter_sabotage_spare()
		return "sabotage_spare"
	if boss != null and boss.hp <= 0:
		_enter_combat_slay()
		return "combat_slay"
	return ""


func _enter_combat_slay() -> void:
	ending_type = "combat_slay"
	bell_alarm_active = false
	if _alarm_ring_mesh != null:
		_alarm_ring_mesh.visible = false
	if boss != null:
		boss.enter_combat_defeated()

	# 幸存小工退入上方通风口探头张望
	for m in _minions:
		m["state"] = MinionState.HIDE_PEEK
		m["carrying"] = false
		(m["beam_mesh"] as MeshInstance3D).visible = false

	# 剩余全部钢梁化作可收集钢材堆！
	salvage_steel_available = live_beams
	collected_salvage_steel = 0
	_spawn_salvage_piles(salvage_steel_available)

	if _sabotage_badge_node != null:
		_sabotage_badge_node.visible = true

	_refresh_boss_hud()
	_refresh_ending_banner()
	_show_toast("击破收官！走过或按 X 回收剩余钢材 (%d 根)！" % salvage_steel_available, Color(0.96, 0.84, 0.42))
	ending_resolved.emit("combat_slay")


func _enter_sabotage_spare() -> void:
	ending_type = "sabotage_spare"
	bell_alarm_active = false
	if _alarm_ring_mesh != null:
		_alarm_ring_mesh.visible = false
	if boss != null:
		boss.enter_npc_spare()

	# 小工恢复轻松温和的维护助手待机
	for m in _minions:
		m["state"] = MinionState.CHEER_IDLE
		m["carrying"] = false
		(m["beam_mesh"] as MeshInstance3D).visible = false
		var lmat := m.get("lamp_mat") as StandardMaterial3D
		if lmat != null:
			lmat.albedo_color = Color(0.46, 0.96, 0.80)
			lmat.emission = Color(0.32, 0.90, 0.72)

	if _blueprint_locker_node != null:
		_blueprint_locker_node.visible = true

	_refresh_boss_hud()
	_refresh_ending_banner()
	_show_toast("断料收编！监工戴回黄铜帽转友好 NPC，靠近按 [X/Y] 交谈！", Color(0.54, 0.98, 0.82))
	ending_resolved.emit("sabotage_spare")


func _spawn_salvage_piles(total_steel: int) -> void:
	if total_steel <= 0:
		return
	var pile_count: int = mini(3, total_steel)
	var base_amt: int = total_steel / pile_count
	var rem: int = total_steel % pile_count
	var xs: Array[float] = [-6.5, 0.0, 5.2]
	for i in range(pile_count):
		var amt: int = base_amt + (1 if i < rem else 0)
		var pile := Node3D.new()
		pile.name = "SalvageSteelPile_%d" % i
		pile.position = Vector3(xs[i], 0.35, 0.35)
		for s in range(mini(amt, 4)):
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.1, 0.24, 0.42)
			bar.mesh = bm
			bar.position = Vector3(0.0, s * 0.26, 0.0)
			bar.rotation.z = (s % 2) * 0.14 - 0.07
			bar.set_surface_override_material(0, _brass_mat)
			pile.add_child(bar)
		salvage_root.add_child(pile)
		_salvage_piles.append({
			"x": xs[i],
			"amount": amt,
			"node": pile,
			"collected": false,
		})


func collect_remaining_salvage_steel() -> int:
	if ending_type != "combat_slay":
		return 0
	var gained: int = 0
	for p in _salvage_piles:
		if not bool(p["collected"]):
			p["collected"] = true
			var amt: int = int(p["amount"])
			collected_salvage_steel += amt
			gained += amt
			var pn := p.get("node") as Node3D
			if pn != null and is_instance_valid(pn):
				pn.visible = false
	if gained > 0:
		if audio_chime != null:
			audio_chime.play_star_pickup()
		salvage_steel_collected.emit(gained, collected_salvage_steel)
		_refresh_ending_banner()
		_show_toast("回收钢材 +%d（已收集 %d / %d 根 · 后续用途预留）" % [gained, collected_salvage_steel, salvage_steel_available], Color(1.0, 0.88, 0.34))
	return gained


func _tick_salvage_and_keepsakes() -> void:
	if player == null:
		return
	var px: float = player.global_position.x
	if ending_type == "combat_slay":
		for p in _salvage_piles:
			if not bool(p["collected"]) and absf(px - float(p["x"])) <= 1.65:
				p["collected"] = true
				var amt: int = int(p["amount"])
				collected_salvage_steel += amt
				var pn := p.get("node") as Node3D
				if pn != null and is_instance_valid(pn):
					pn.visible = false
				if audio_chime != null:
					audio_chime.play_star_pickup()
				salvage_steel_collected.emit(amt, collected_salvage_steel)
				_refresh_ending_banner()
				_show_toast("回收钢材 +%d（已收集 %d / %d 根 · 后续用途预留）" % [amt, collected_salvage_steel, salvage_steel_available], Color(1.0, 0.88, 0.34))
		if _sabotage_badge_node != null and _sabotage_badge_node.visible and absf(px - _sabotage_badge_node.position.x) <= 1.55:
			_sabotage_badge_node.visible = false
			sabotage_badge_collected = true
			if audio_chime != null:
				audio_chime.play_orb_pickup()
			_show_toast("拾取纪念品：裂毁破坏徽章（D-05 零错失）", Color(0.56, 0.94, 0.98))
	elif ending_type == "sabotage_spare":
		if _blueprint_locker_node != null and _blueprint_locker_node.visible and absf(px - _blueprint_locker_node.position.x) <= 1.65:
			_blueprint_locker_node.visible = false
			combat_blueprint_collected = true
			if audio_chime != null:
				audio_chime.play_orb_pickup()
			_show_toast("开启蓝图柜：战斗插件蓝图（D-05 零错失）", Color(0.46, 0.96, 1.0))


func _tick_npc_proximity_and_interact() -> void:
	if player == null or boss == null or not boss.npc_mode:
		return
	var near: bool = absf(player.global_position.x - boss.global_position.x) <= 3.8
	boss.set_npc_prompt_visible(near)
	var cur_cd: float = float(player._attack_cooldown)
	var just_swung: bool = cur_cd > _prev_player_attack_cd + 0.05
	_prev_player_attack_cd = cur_cd
	if near and just_swung:
		interact_with_boss_npc()


func interact_with_boss_npc() -> bool:
	if boss == null or not boss.npc_mode:
		return false
	npc_dialogue_open = true
	last_npc_line = NPC_PLACEHOLDER_LINE
	_npc_bubble_timer = 5.0
	if _npc_bubble_label != null:
		_npc_bubble_label.text = NPC_PLACEHOLDER_LINE
		_npc_bubble_label.position = boss.global_position + Vector3(0.0, 5.2, 0.8)
		_npc_bubble_label.visible = true
	if audio_chime != null:
		audio_chime.play_save_bell()
	npc_interacted.emit(NPC_ID, NPC_PLACEHOLDER_LINE)
	_show_toast(NPC_PLACEHOLDER_LINE, Color(0.72, 0.98, 0.84))
	return true


# ── 单向侧台、重置、镜头与 HUD ──

func _build_oneway_platforms() -> void:
	if oneway_root == null:
		return
	_oneway_bodies.clear()
	for spec in ONEWAY_SPECS:
		var pos: Vector3 = spec["pos"]
		var sz: Vector3 = spec["size"]
		var body := StaticBody3D.new()
		body.name = String(spec["name"])
		body.position = pos
		body.set_script(preload("res://scripts/wall_surface.gd"))
		body.set("surface_kind", WallSurface.SurfaceKind.SOLID)
		oneway_root.add_child(body)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sz
		col.shape = box
		body.add_child(col)
		var vis := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		vis.mesh = bm
		vis.set_surface_override_material(0, _steel_mat)
		body.add_child(vis)
		_oneway_bodies.append({"col": col, "top_y": pos.y + sz.y * 0.5})


func _update_oneway_platforms() -> void:
	if player == null:
		return
	var foot_y: float = player.global_position.y - 0.56
	var drop_through: bool = Input.is_action_pressed(&"move_down") and Input.is_action_just_pressed(&"jump_glide")
	for info in _oneway_bodies:
		var col := info["col"] as CollisionShape3D
		var top_y: float = float(info["top_y"])
		if col != null:
			col.disabled = not ((foot_y >= top_y - 0.16) and (player.velocity.y <= 0.8) and not drop_through)


func full_retry_reset() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		node.queue_free()
	_reset_inventory_and_visuals()
	boss.force_retry_reset()
	player.reset_for_playground(PLAYER_SPAWN)
	player.respawn_position = PLAYER_SPAWN
	_prev_player_attack_cd = 0.0
	spawn_minion(false)
	spawn_minion(false)
	_refresh_all_hud()
	_show_toast("已重打！18 梁就位 · 断料槽 7 灯 · 监工 220/220 HP", Color(1.0, 0.88, 0.42))


func _update_camera(delta: float) -> void:
	var cur_z: float = CAM_PANORAMA_Z if bell_alarm_active else CAM_BATTLE_Z
	var focus_x: float = clampf(lerpf(player.global_position.x, boss.global_position.x, 0.35), -5.0, 5.0)
	var desired := Vector3(focus_x, 5.8, cur_z)
	camera.position = camera.position.lerp(desired, minf(1.0, delta * 6.5))
	camera.position.z = lerpf(camera.position.z, cur_z, minf(1.0, delta * 6.5))
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _spawn_spark_burst(pos: Vector3, color: Color, count: int) -> void:
	for _i in range(count):
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.15, 0.15, 0.15)
		sp.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		sp.set_surface_override_material(0, mat)
		bridge_root.add_child(sp)
		sp.global_position = pos
		var vel := Vector3(randf_range(-4.0, 4.0), randf_range(1.2, 5.6), randf_range(-0.6, 0.6))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sp, "global_position", pos + vel * 0.32, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(sp, "scale", Vector3.ZERO, 0.32)
		tw.chain().tween_callback(sp.queue_free)


func _spawn_world_popup(text: String, color: Color, pos: Vector3) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 32
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.modulate = color
	lbl.outline_size = 6
	lbl.outline_modulate = Color(0.04, 0.06, 0.09, 0.95)
	if _sys_font != null:
		lbl.font = _sys_font
	lbl.top_level = true
	bridge_root.add_child(lbl)
	lbl.global_position = pos
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", pos.y + 0.95, 0.9)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.9).set_delay(0.28)
	tw.chain().tween_callback(lbl.queue_free)


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or player.has_swallowed_projectile:
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_active = false
	if is_instance_valid(player) and not player.has_swallowed_projectile:
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(0.92, 0.96, 1.0, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.72, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _build_hp_pips() -> void:
	for c in hp_row.get_children():
		c.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 13)
		pip.color = Color(0.92, 0.35, 0.26)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _build_bulb_pips() -> void:
	for c in bulb_row.get_children():
		c.queue_free()
	_bulb_pips.clear()
	for _i in range(BULB_COUNT):
		var bulb := ColorRect.new()
		bulb.custom_minimum_size = Vector2(16, 16)
		bulb.color = Color(1.0, 0.78, 0.22)
		bulb_row.add_child(bulb)
		_bulb_pips.append(bulb)


func _refresh_bulb_pips() -> void:
	for i in range(_bulb_pips.size()):
		if i < bulbs_left:
			_bulb_pips[i].color = Color(1.0, 0.78, 0.22)
		else:
			_bulb_pips[i].color = Color(0.16, 0.20, 0.24, 0.85)


func _refresh_player_hud() -> void:
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.92, 0.35, 0.26) if i < player.hp else Color(0.22, 0.25, 0.32, 0.7)
	energy_bar.max_value = maxf(1.0, player.max_normal_energy)
	energy_bar.value = player.normal_energy
	energy_label.text = "%d" % int(roundf(player.normal_energy))
	overcharge_text.text = "爆槽 %.1f / %d" % [player.overcharge_energy / 100.0, player.overcharge_max]
	state_label.text = "状态：" + player.get_state_label_text()


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	boss_hp_bar.max_value = boss.max_hp
	boss_hp_bar.value = boss.hp
	boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]


func _refresh_shaft_hud() -> void:
	if hammer_label != null:
		hammer_label.text = "敲锤 %d / %d%s" % [topples_completed, MAX_TOPPLES, (" · 导轨" if hammer_on_rail else "")]
	if rack_stat_label != null:
		rack_stat_label.text = "备梁 %d · 立 %d/%d · 倒 %d · 掉 %d · 裂 %d" % [rack_spare_count, get_standing_count(), SLOT_COUNT, get_fallen_count(), _dropped_intact_beams.size(), _cracked_beams.size()]
	if alarm_label != null:
		if bell_alarm_active:
			alarm_label.text = "警铃 %.2fs！" % bell_alarm_timer
			alarm_label.add_theme_color_override("font_color", Color(1.0, 0.30, 0.22))
		else:
			alarm_label.text = "栓 %d/%d%s" % [bolt_pulls_used, MAX_BOLT_PULLS, ("（就绪）" if bolt_pull_available else "")]
			alarm_label.add_theme_color_override("font_color", Color(0.46, 0.94, 0.92))


func _refresh_ending_banner() -> void:
	if ending_banner == null or banner_text == null:
		return
	if ending_type == "combat_slay":
		ending_banner.visible = true
		banner_text.text = "击破收官！回收钢材：%d / %d 根（后续用途预留）· 按 R 重打" % [collected_salvage_steel, salvage_steel_available]
	elif ending_type == "sabotage_spare":
		ending_banner.visible = true
		banner_text.text = "断料停战！监工已转为友好 NPC（靠近按 X/Y 交谈占位）· 按 R 重打"
	elif ending_type == "":
		ending_banner.visible = false


func _refresh_all_hud() -> void:
	_refresh_player_hud()
	_refresh_boss_hud()
	_refresh_shaft_hud()
	_refresh_bulb_pips()
	_refresh_ending_banner()


func _show_toast(message: String, color: Color) -> void:
	if toast_label == null:
		return
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 3.4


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
	var hud_node := get_node_or_null("HUD")
	if hud_node != null:
		_apply_font_recursive(hud_node, _sys_font)


func _apply_font_recursive(node: Node, font: Font) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", font)
	elif node is Button:
		(node as Button).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
