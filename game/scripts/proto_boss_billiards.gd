extends Node3D

## 06 / F7「镜子飞蛾 Boss · 司镜棱翁」（D-75 去皮重写 · 永久 0.0g 八角星核共振舱）总控脚本
## - 28m × 16m 八角星空观测舱（X ∈ [-14, 14], Y ∈ [0, 16]），四周 SOLID(0) 厚 >= 2.0m，零 BRITTLE、零尖刺
## - 4 面斜切 45° 银铜角镜（双向折返：玩家 D-60 棱弹与 Boss 10° 聚光扫射幕共用同一光学光线追踪函数！）
## - 5 颗悬浮八面体瓷金共鸣晶核（穿晶升伤 4→9→14→18 HP 并动态延伸下一段预览光线；B+RB 撞碎炸 6 HP 清弹返 50% 蓝！）
## - 2 只手动复压手轮阀（共享 22s CD；砸开/激活补满 12s 空气，骤入气流掀翼硬直 Boss 1.1s！）
## - 6 根黄铜抓钩锚柱（GrappleAnchor，P2 真空期 RT 飞渡保命！）
## - P1 常压 0.0g（A 水母 + 按住 A 刹车）；P2（54 HP）循环「有气 12s ↔ 真空 8s」（in_vacuum=true）
## - D-60 真时停 1.6s（Engine.time_scale = 0.0 + 真实墙钟 + 线性缩减箭头 + 1 次镜反动态穿晶延伸预览）

const CHAMBER_MIN_X: float = -14.0
const CHAMBER_MAX_X: float = 14.0
const CHAMBER_MIN_Y: float = 0.0
const CHAMBER_MAX_Y: float = 16.0
const CORNER_BEVEL: float = 4.2

const CRYSTAL_RADIUS: float = 0.72
const CRYSTAL_RESPAWN_DURATION: float = 6.5
const CRYSTAL_SMASH_CLEAR_RADIUS: float = 7.5
const CRYSTAL_SMASH_ENERGY_REFUND_RATIO: float = 0.50

const VALVE_RADIUS: float = 1.15
const VALVE_SHARED_COOLDOWN: float = 22.0
const AIR_PHASE_DURATION: float = 12.0
const VACUUM_PHASE_DURATION: float = 8.0

const PRISM_FREEZE_DURATION: float = 1.60
const PRISM_BOLT_SPEED: float = 29.0
const PRISM_BASE_LEN: float = 24.0
const PRISM_CRYSTAL_LEN_BONUS: float = 14.0
const PRISM_DAMAGE_TABLE: Array[int] = [4, 9, 14, 18]

const HEAVY_ANCHOR_RETURN_SPEED: float = 28.0
const SHARD_DEFLECT_SPEED: float = 23.0
const CHAIN_PARRY_BUFFER_DUR: float = 0.24
const CHAIN_PARRY_SCAN_RADIUS: float = 4.6

const PLAYER_SPAWN_POS := Vector3(-9.2, 8.0, 0.0)
const MIX_RATE: float = 44100.0

const CRYSTAL_SPOTS: Array[Vector2] = [
	Vector2(-5.5, 11.4),
	Vector2(5.5, 11.4),
	Vector2(0.0, 8.0),
	Vector2(-5.5, 4.6),
	Vector2(5.5, 4.6),
]

const VALVE_POSITIONS: Array[Vector2] = [
	Vector2(-13.15, 5.8),
	Vector2(13.15, 5.8),
]

const GRAPPLE_ANCHOR_POSITIONS: Array[Vector3] = [
	Vector3(-8.8, 12.0, 0.0),
	Vector3(0.0, 13.0, 0.0),
	Vector3(8.8, 12.0, 0.0),
	Vector3(-8.8, 4.0, 0.0),
	Vector3(0.0, 3.0, 0.0),
	Vector3(8.8, 4.0, 0.0),
]

# 8 面八角光学边界（4 轴向墙 + 4 斜切 45° 银铜角镜，point 为内壁点，normal 指向舱内）
var _chamber_planes: Array[Dictionary] = []

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossBilliards = $BossBilliards
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var chamber_decor_root: Node3D = $ChamberDecor
@onready var crystals_root: Node3D = $Crystals
@onready var valves_root: Node3D = $Valves
@onready var anchors_root: Node3D = $GrappleAnchors
@onready var projectiles_root: Node3D = $Projectiles
@onready var beam_vfx_root: Node3D = $BeamVFX
@onready var preview_vfx_root: Node3D = $OpticalPreviewVFX
@onready var escape_door_area: Area3D = $Arena/EscapeZone

# HUD 节点
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeText
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var atmosphere_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/AtmosphereLabel
@onready var valve_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/ValveLabel
@onready var crystal_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/CrystalLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 机关与投射物状态
var crystals: Array[Dictionary] = []
var valves: Array[Dictionary] = []
var grapple_anchors: Array[GrappleAnchor] = []
var active_shards: Array[Dictionary] = []
var active_player_bolts: Array[Dictionary] = []
var active_heavy_anchors: Array[Dictionary] = []
var active_incoming_prism_orb: EnemyProjectile = null

# 大气循环与手轮阀共享冷却
var vacuum_cycle_enabled: bool = false
var vacuum_phase: bool = false
var atmosphere_timer: float = AIR_PHASE_DURATION
var valve_cooldown_timer: float = 0.0
var last_valve_activation_ok: bool = false

# D-60 1.6s 真时停穿晶折射瞄准
var aim_freeze_active: bool = false
var aim_timer: float = 0.0
var aim_dir: Vector2 = Vector2.RIGHT
var aim_last_ticks_usec: int = 0
var aim_require_lb_release: bool = false
var last_preview_ray: Dictionary = {}
var last_prism_damage: int = 0
var last_shard_damage: int = 0
var last_crystal_smash_damage: int = 0
var last_anchor_return_damage: int = 0
var _aim_confirm_was_down: Dictionary = {}

# 连弹缓冲与输入边沿
var _chain_parry_buffer: float = 0.0
var _chain_parry_combo: int = 0
var _lb_was_down: bool = false
var _atk_was_down: bool = false
var _chime_was_down: bool = false
var _beam_hit_cd: float = 0.0
var _escape_grace_timer: float = 0.6
var _quit_confirm_timer: float = 0.0
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.14
var _hitstop_active: bool = false
var _anim_time: float = 0.0
var chamber_gravity_ratio: float = 0.0 # D-85：默认 0.0g，供外部生态切换接口覆盖

var _sys_font: SystemFont = null
var _hp_pips: Array[ColorRect] = []

# 视觉池
var _preview_dash_pool: Array[MeshInstance3D] = []
var _preview_bounce_markers: Array[MeshInstance3D] = []
var _aim_arrow: Node3D = null
var _aim_arrow_mat: StandardMaterial3D = null
var _aim_dmg_label: Label3D = null
var _beam_seg_pool: Array[MeshInstance3D] = []
var _beam_seg_mats: Array[StandardMaterial3D] = []
var _beam_bounce_dots: Array[MeshInstance3D] = []
var _beam_dot_mats: Array[StandardMaterial3D] = []
var _beam_sector_mesh: MeshInstance3D = null

const BEAM_MAX_BOUNCES: int = 5
const BEAM_MAX_LEN: float = 96.0
const BEAM_LETHAL_BOUNCES: int = 2 # 第 0/1/2 段（直射+前2次反射）有伤害，第 3/4/5 次反射变弱仅作无害光影余波
var _beam_sector_imm: ImmediateMesh = null
var _beam_sector_mat: StandardMaterial3D = null
var _beam_edge_start: MeshInstance3D = null
var _beam_edge_end: MeshInstance3D = null
var _beam_edge_mat: StandardMaterial3D = null
var _backdrop_mat: StandardMaterial3D = null
var _current_beam_segments: Array[Dictionary] = []

# 独立轻量水晶/棱镜清鸣合成器
var _sfx_player: AudioStreamPlayer = null
var _sfx_playback: AudioStreamGeneratorPlayback = null
var _sfx_voices: Array[Dictionary] = []


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_init_chamber_planes()
	_setup_prism_sfx()
	_build_hp_pips()
	_build_chamber_decor()
	_build_crystals()
	_build_valves()
	_build_grapple_anchors()
	_build_preview_pool()
	_build_beam_pool()
	_apply_cjk_system_font()

	if player != null:
		player.audio_chime = audio_chime
		player.gravity_strength = 0.0
		player.gravity_dir = Vector3.ZERO
		player.flipper_override_active = false
		player.set_in_vacuum(false)
		player.respawn_position = PLAYER_SPAWN_POS
		player.global_position = PLAYER_SPAWN_POS
		player.velocity = Vector3.ZERO
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_show_toast)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if camera != null:
		camera.position = Vector3(0.0, 8.0, 25.2)
		camera.fov = 42.0

	if boss != null:
		boss.audio_chime = audio_chime
		boss.set_player_ref(player)
		boss.set_mutex_callbacks(Callable(self, "has_active_prism_bolt"), Callable(self, "has_active_shards"))
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.shard_volley_requested.connect(_on_shard_volley_requested)
		boss.prism_bolt_requested.connect(_on_prism_bolt_requested)
		boss.anchor_heavy_requested.connect(_on_anchor_heavy_requested)
		boss.beam_sweep_updated.connect(_on_beam_sweep_updated)
		boss.defeated_signal.connect(_on_boss_defeated)
		boss.boss_feedback.connect(_show_toast)
		boss.camera_shake_requested.connect(_on_camera_shake)
		boss.hitstop_requested.connect(_on_hitstop)

	if escape_door_area != null:
		escape_door_area.body_entered.connect(_on_escape_zone_entered)
	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)

	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("06 · 镜子飞蛾！★主反击：等金球 [LB] 接球 → 穿晶 4/9/14/18 HP！", Color(1.0, 0.90, 0.34))


## D-85 生态兼容接口：支持多周目自由挪舱改变重力倍率（默认 0.0g）
func set_chamber_gravity(g_ratio: float) -> void:
	chamber_gravity_ratio = maxf(0.0, g_ratio)
	if player != null:
		player.gravity_strength = 34.0 * chamber_gravity_ratio
		player.gravity_dir = Vector3.DOWN if chamber_gravity_ratio > 0.001 else Vector3.ZERO
	_refresh_meta_hud()


## D-85 生态兼容接口：显式切换真空/常压状态
func set_vacuum_mode(vac: bool) -> void:
	vacuum_phase = vac
	if player != null:
		player.set_in_vacuum(vac)
	if boss != null:
		boss.set_in_vacuum(vac)
	_refresh_meta_hud()


func _exit_tree() -> void:
	# 安全铁律：无条件恢复 Engine.time_scale = 1.0 并清理音频缓冲
	aim_freeze_active = false
	Engine.time_scale = 1.0
	_sfx_voices.clear()
	_sfx_playback = null
	if _sfx_player != null:
		_sfx_player.stop()
		_sfx_player.stream = null


func _init_chamber_planes() -> void:
	var inv_s2: float = 1.0 / sqrt(2.0)
	_chamber_planes = [
		{"point": Vector2(0.0, CHAMBER_MIN_Y), "normal": Vector2(0.0, 1.0), "is_mirror": false, "name": &"floor"},
		{"point": Vector2(0.0, CHAMBER_MAX_Y), "normal": Vector2(0.0, -1.0), "is_mirror": false, "name": &"ceiling"},
		{"point": Vector2(CHAMBER_MIN_X, 8.0), "normal": Vector2(1.0, 0.0), "is_mirror": false, "name": &"left_wall"},
		{"point": Vector2(CHAMBER_MAX_X, 8.0), "normal": Vector2(-1.0, 0.0), "is_mirror": false, "name": &"right_wall"},
		{"point": Vector2(CHAMBER_MIN_X + CORNER_BEVEL * 0.5, CHAMBER_MAX_Y - CORNER_BEVEL * 0.5), "normal": Vector2(inv_s2, -inv_s2), "is_mirror": true, "name": &"mirror_tl"},
		{"point": Vector2(CHAMBER_MAX_X - CORNER_BEVEL * 0.5, CHAMBER_MAX_Y - CORNER_BEVEL * 0.5), "normal": Vector2(-inv_s2, -inv_s2), "is_mirror": true, "name": &"mirror_tr"},
		{"point": Vector2(CHAMBER_MIN_X + CORNER_BEVEL * 0.5, CHAMBER_MIN_Y + CORNER_BEVEL * 0.5), "normal": Vector2(inv_s2, inv_s2), "is_mirror": true, "name": &"mirror_bl"},
		{"point": Vector2(CHAMBER_MAX_X - CORNER_BEVEL * 0.5, CHAMBER_MIN_Y + CORNER_BEVEL * 0.5), "normal": Vector2(-inv_s2, inv_s2), "is_mirror": true, "name": &"mirror_br"},
	]


func has_active_prism_bolt() -> bool:
	if aim_freeze_active:
		return true
	if active_incoming_prism_orb != null and is_instance_valid(active_incoming_prism_orb) and not active_incoming_prism_orb.is_queued_for_deletion():
		return true
	return not active_player_bolts.is_empty()


func has_active_shards() -> bool:
	for s in active_shards:
		if not bool(s["reflected"]):
			return true
	return false


func active_crystal_count() -> int:
	var n: int = 0
	for c in crystals:
		if bool(c["active"]):
			n += 1
	return n


func _process(delta: float) -> void:
	_tick_prism_sfx()

	# 若主角刚用 LB 吞入主星核棱弹（time_scale == 0.0），立刻升级为 1.6s 穿晶折返瞄准！
	if player != null and player.has_swallowed_projectile and not aim_freeze_active:
		_promote_swallowed_prism_to_aim_freeze()
		return

	if aim_freeze_active:
		var now_usec: int = Time.get_ticks_usec()
		var raw_dt: float = clampf(float(now_usec - aim_last_ticks_usec) / 1000000.0, 0.0, 0.1)
		aim_last_ticks_usec = now_usec
		tick_aim_freeze(raw_dt)
		return

	_anim_time += delta
	_update_visuals(delta)
	_update_camera_shake(delta)
	if boss != null and boss_state_label != null:
		boss_state_label.text = boss.get_state_label()
	_refresh_meta_hud()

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
		_show_toast("1.5 秒内再按 Esc 退出（脱战按 T · 重打按 R）", Color(1.0, 0.84, 0.36))


func _physics_process(delta: float) -> void:
	if aim_freeze_active:
		tick_aim_freeze(0.0)
		return

	_escape_grace_timer = maxf(0.0, _escape_grace_timer - delta)
	_beam_hit_cd = maxf(0.0, _beam_hit_cd - delta)
	_chain_parry_buffer = maxf(0.0, _chain_parry_buffer - delta)

	step_atmosphere(delta)
	_clamp_player_inside_octagon()
	_handle_player_actions(delta)
	_step_crystals(delta)
	_step_shards(delta)
	_step_player_prism_bolts(delta)
	_step_heavy_anchors(delta)
	_check_beam_player_hit()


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


## ── 大气呼吸周期：P1 常压 / P2 有气 12s ↔ 真空 8s + 手轮阀共享 22s CD ──
func step_atmosphere(delta: float) -> void:
	if valve_cooldown_timer > 0.0:
		valve_cooldown_timer = maxf(0.0, valve_cooldown_timer - delta)

	if not vacuum_cycle_enabled or (boss != null and boss.is_defeated):
		vacuum_phase = false
		if player != null and player.in_vacuum:
			player.set_in_vacuum(false)
		if boss != null and boss.in_vacuum:
			boss.set_in_vacuum(false)
		return

	atmosphere_timer -= delta
	if atmosphere_timer <= 0.0:
		vacuum_phase = not vacuum_phase
		atmosphere_timer = VACUUM_PHASE_DURATION if vacuum_phase else AIR_PHASE_DURATION
		if player != null:
			player.set_in_vacuum(vacuum_phase)
		if boss != null:
			boss.set_in_vacuum(vacuum_phase)
		if vacuum_phase:
			_show_toast("⚠ 抽气真空 8.0s！A水母失效 → 用 RB喷气 / RT锚柱 / 砸手轮阀！", Color(0.72, 0.78, 1.0))
			_play_sfx(280.0, 120.0, 0.42, 6.0, 0.34)
		else:
			_show_toast("✓ 舱压恢复 12.0s！水母 360° 与张伞刹车就绪！", Color(0.52, 0.98, 0.90))
			_play_sfx(420.0, 680.0, 0.32, 8.0, 0.28)


## 激活/砸开手动复压手轮阀（共享 22s CD → 补 12s 空气 + 气流掀翻飞蛾翼硬直 1.1s！）
func try_activate_valve(valve_idx: int) -> bool:
	last_valve_activation_ok = false
	if valve_idx < 0 or valve_idx >= valves.size():
		return false
	if valve_cooldown_timer > 0.0:
		_show_toast("手轮阀充能中（共享冷却 %.1fs）" % valve_cooldown_timer, Color(0.96, 0.74, 0.38))
		return false

	valve_cooldown_timer = VALVE_SHARED_COOLDOWN
	vacuum_phase = false
	atmosphere_timer = AIR_PHASE_DURATION
	if player != null:
		player.set_in_vacuum(false)
	if boss != null:
		boss.set_in_vacuum(false)

	var v_pos: Vector2 = valves[valve_idx]["pos"]
	var push_dir: Vector2 = Vector2(1.0, 0.0) if v_pos.x < 0.0 else Vector2(-1.0, 0.0)
	if boss != null and not boss.is_defeated:
		boss.apply_air_gust_stagger(BossBilliards.AIR_GUST_STAGGER, push_dir)

	_spawn_ring_burst(Vector3(v_pos.x, v_pos.y, 0.25), Color(0.46, 0.98, 0.96), 4.8, 0.48)
	_spawn_ring_burst(Vector3(0.0, 8.0, 0.15), Color(0.58, 0.96, 1.0), 8.2, 0.55)
	_play_sfx(520.0, 1180.0, 0.44, 5.5, 0.40)
	_on_camera_shake(0.20, 0.18)
	last_valve_activation_ok = true
	_show_toast("嘶——！手轮阀复压 12s 空气 + 气流掀翼硬直 Boss 1.1s！(双阀CD 22s)", Color(0.50, 1.0, 0.92))
	return true


## ── 玩家操作联动：容错连弹缓冲（忽略 0.16s 后摇）、X/J 砸阀、B+RB 撞晶核返 50% 蓝 ──
func _handle_player_actions(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var lb_down: bool = Input.is_action_pressed(&"bell_tuck")
	var atk_down: bool = Input.is_action_pressed(&"attack")
	var chime_down: bool = Input.is_action_pressed(&"chime")
	var iron_down: bool = Input.is_action_pressed(&"iron_ball")
	var just_lb: bool = lb_down and not _lb_was_down
	var just_atk: bool = atk_down and not _atk_was_down
	var just_chime: bool = chime_down and not _chime_was_down
	_lb_was_down = lb_down
	_atk_was_down = atk_down
	_chime_was_down = chime_down

	var p_pos := Vector2(player.global_position.x, player.global_position.y)

	# 1. 碎星连弹容错缓冲：存在在飞碎星时，按 LB 忽略 0.16s 空挥后摇，保持丝滑连弹 *叮叮叮*！
	if just_lb and not iron_down:
		_chain_parry_buffer = CHAIN_PARRY_BUFFER_DUR
		if has_shard_within(p_pos, CHAIN_PARRY_SCAN_RADIUS):
			ignore_player_parry_whiff_for_chain()

	# 2. 若缓冲有效且附近有碎星进入近身圈，自动清后摇并完成连弹！
	if _chain_parry_buffer > 0.0:
		_try_chain_deflect_shards(p_pos)

	# 3. 检测 B+LB 重钟反轰来袭黑曜重锚核
	if (just_lb and iron_down) or (player.get_active_parry_tier() == &"heavy" and player._parry_window_timer > 0.0):
		_try_heavy_parry_obsidian_anchors(p_pos)

	# 4. X/J 挥鞭 或 Y 敲钟靠近手轮阀即可触发复压！
	if just_atk or just_chime:
		for i in range(valves.size()):
			if p_pos.distance_to(valves[i]["pos"]) <= VALVE_RADIUS + 1.55:
				try_activate_valve(i)
				break

	# 5. B+RB 铁球喷气高速撞晶核 → 炸 6 HP + 清周围碎星 + 返 50% 普通能量！
	var is_jet_ball: bool = player.current_state == EevoPlayer.MoveState.IRON_JET or (player.current_state == EevoPlayer.MoveState.IRON_BALL and player.velocity.length() >= 8.0)
	if is_jet_ball:
		for i in range(crystals.size()):
			if not bool(crystals[i]["active"]):
				continue
			if p_pos.distance_to(crystals[i]["pos"]) <= CRYSTAL_RADIUS + 0.85:
				smash_crystal_by_jet_ball(i)
				break


func has_shard_within(pos: Vector2, radius: float) -> bool:
	for s in active_shards:
		if not bool(s["reflected"]) and pos.distance_to(s["pos"]) <= radius:
			return true
	return false


func ignore_player_parry_whiff_for_chain() -> void:
	if player == null:
		return
	player._parry_whiff_recovery_timer = 0.0
	player._parry_cooldown_timer = 0.0
	if player._parry_window_timer <= 0.0:
		player._parry_window_timer = EevoPlayer.LIGHT_PARRY_WINDOW
		player._parry_tier = &"light"


func _clamp_player_inside_octagon() -> void:
	if player == null or not is_instance_valid(player):
		return
	player.gravity_strength = 34.0 * chamber_gravity_ratio
	player.gravity_dir = Vector3.DOWN if chamber_gravity_ratio > 0.001 else Vector3.ZERO
	var p := Vector2(player.global_position.x, player.global_position.y)
	for pl in _chamber_planes:
		var n: Vector2 = pl["normal"]
		var pt: Vector2 = pl["point"]
		var signed_d: float = (p - pt).dot(n)
		if signed_d < 0.48:
			p += n * (0.48 - signed_d)
	player.global_position = Vector3(p.x, p.y, 0.0)


## ── 核心公共光学光线追踪（玩家 D-60 棱弹 & Boss 10° 聚光扫射幕共用！）──
func trace_optical_ray(start_pos: Vector2, dir: Vector2, max_bounces: int = 1, max_total_len: float = PRISM_BASE_LEN, extend_through_crystals: bool = true) -> Dictionary:
	var p: Vector2 = start_pos
	var d: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var pts: Array[Vector2] = [p]
	var bounce_pts: Array[Vector2] = []
	var mirror_bounce_pts: Array[Vector2] = []
	var pierced_ids: Array[int] = []
	var rem_len: float = max_total_len
	var allowed_bounces: int = max_bounces
	var bounces_done: int = 0
	var max_bounces_cap: int = maxi(5, max_bounces)

	var seg_safety: int = 0
	while rem_len > 0.05 and seg_safety < 8:
		seg_safety += 1
		var best_t: float = rem_len
		var hit_normal := Vector2.ZERO
		var hit_is_mirror: bool = false
		var hit_plane: bool = false

		for pl in _chamber_planes:
			var n: Vector2 = pl["normal"]
			var denom: float = d.dot(n)
			if denom >= -0.0001:
				continue
			var pt: Vector2 = pl["point"]
			var t: float = (pt - p).dot(n) / denom
			if t >= 0.005 and (t < best_t or (not hit_plane and is_equal_approx(t, best_t))):
				best_t = t
				hit_normal = n
				hit_is_mirror = bool(pl["is_mirror"])
				hit_plane = true

		# 检查此段光束穿过的悬浮晶核（穿晶动态延伸下一段预览距离并提升折射次数！）
		if extend_through_crystals:
			var seg_hits: Array[Dictionary] = []
			for ci in range(crystals.size()):
				if not bool(crystals[ci]["active"]) or pierced_ids.has(ci):
					continue
				var cpos: Vector2 = crystals[ci]["pos"]
				var proj_t: float = (cpos - p).dot(d)
				if proj_t >= 0.05 and proj_t <= best_t:
					var closest: Vector2 = p + d * proj_t
					if closest.distance_to(cpos) <= CRYSTAL_RADIUS + 0.14:
						seg_hits.append({"id": ci, "t": proj_t})
			seg_hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))
			var newly_pierced: bool = false
			for sh in seg_hits:
				var cid: int = int(sh["id"])
				if not pierced_ids.has(cid):
					pierced_ids.append(cid)
					rem_len += PRISM_CRYSTAL_LEN_BONUS
					allowed_bounces = mini(max_bounces_cap, allowed_bounces + 1)
					newly_pierced = true
			if newly_pierced and not hit_plane:
				best_t = rem_len
				for pl in _chamber_planes:
					var n2: Vector2 = pl["normal"]
					var denom2: float = d.dot(n2)
					if denom2 >= -0.0001:
						continue
					var pt2: Vector2 = pl["point"]
					var t2: float = (pt2 - p).dot(n2) / denom2
					if t2 >= 0.005 and (t2 < best_t or (not hit_plane and is_equal_approx(t2, best_t))):
						best_t = t2
						hit_normal = n2
						hit_is_mirror = bool(pl["is_mirror"])
						hit_plane = true

		var next_p: Vector2 = p + d * best_t
		pts.append(next_p)
		rem_len -= best_t

		if hit_plane and bounces_done < allowed_bounces:
			bounces_done += 1
			bounce_pts.append(next_p)
			if hit_is_mirror:
				mirror_bounce_pts.append(next_p)
			d = (d - 2.0 * d.dot(hit_normal) * hit_normal).normalized()
			p = next_p + hit_normal * 0.015
		else:
			break

	return {
		"points": pts,
		"bounce_points": bounce_pts,
		"mirror_bounce_points": mirror_bounce_pts,
		"bounce_count": bounces_done,
		"mirror_bounces": mirror_bounce_pts.size(),
		"crystals_pierced": pierced_ids.size(),
		"crystal_ids": pierced_ids,
		"projected_damage": get_prism_damage_for_crystals(pierced_ids.size()),
	}


func get_prism_damage_for_crystals(crystal_count: int) -> int:
	var idx: int = clampi(crystal_count, 0, PRISM_DAMAGE_TABLE.size() - 1)
	return PRISM_DAMAGE_TABLE[idx]


## ── D-60 1.6s 真时停：接住金琥珀主星核棱弹 → 动态穿晶折返狙击！──
func _promote_swallowed_prism_to_aim_freeze() -> void:
	var init_dir: Vector3 = player._get_swallow_aim_dir()
	var lb_held: bool = Input.is_action_pressed(&"bell_tuck")
	player._clear_swallow_state()
	active_incoming_prism_orb = null
	enter_prism_aim_freeze(lb_held, Vector2(init_dir.x, init_dir.y))
	_show_toast("铛！接住主星核棱弹 → 1.6s 真时停！借 45° 镜穿晶最高 18 HP！", Color(1.0, 0.92, 0.34))


func enter_prism_aim_freeze(via_lb: bool = false, override_dir: Vector2 = Vector2.ZERO) -> bool:
	aim_freeze_active = true
	aim_timer = PRISM_FREEZE_DURATION
	aim_last_ticks_usec = Time.get_ticks_usec()
	aim_require_lb_release = via_lb
	var input_2d: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_down", &"move_up")
	if override_dir.length_squared() > 0.0225:
		aim_dir = override_dir.normalized()
	elif input_2d.length_squared() > 0.0225:
		aim_dir = input_2d.normalized()
	else:
		aim_dir = _compute_default_prism_aim()

	_aim_confirm_was_down.clear()
	for action in [&"attack", &"jump_glide", &"chime", &"dash_jet"]:
		_aim_confirm_was_down[action] = Input.is_action_pressed(action)

	Engine.time_scale = 0.0
	_refresh_aim_preview_visuals()
	_play_sfx(920.0, 1480.0, 0.14, 18.0, 0.32)
	_refresh_player_hud()
	return true


func tick_aim_freeze(raw_dt: float) -> void:
	if not aim_freeze_active:
		return
	var input_2d: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_down", &"move_up")
	if input_2d.length_squared() > 0.0225:
		aim_dir = input_2d.normalized()

	var release_fire: bool = aim_require_lb_release and not Input.is_action_pressed(&"bell_tuck")
	var fresh_confirm: bool = false
	for action in [&"attack", &"jump_glide", &"chime", &"dash_jet"]:
		var down: bool = Input.is_action_pressed(action)
		var was_down: bool = bool(_aim_confirm_was_down.get(action, false))
		if down and not was_down:
			fresh_confirm = true
		_aim_confirm_was_down[action] = down

	if raw_dt > 0.0:
		aim_timer = maxf(0.0, aim_timer - raw_dt)

	_refresh_aim_preview_visuals()

	if release_fire or fresh_confirm or aim_timer <= 0.0:
		fire_prism_bolt()


func get_aim_arrow_ratio() -> float:
	if not aim_freeze_active:
		return 0.0
	return clampf(aim_timer / maxf(0.01, PRISM_FREEZE_DURATION), 0.0, 1.0)


func fire_prism_bolt() -> Dictionary:
	if not aim_freeze_active:
		return {}
	var dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var start_pos := Vector2(player.global_position.x, player.global_position.y) if player != null else Vector2(-6.0, 8.0)
	_clear_aim_freeze()
	var bolt := spawn_player_prism_bolt(start_pos + dir * 0.85, dir)
	_play_sfx(1180.0, 560.0, 0.24, 10.0, 0.44)
	_spawn_ring_burst(Vector3(start_pos.x, start_pos.y, 0.25), Color(1.0, 0.90, 0.32), 1.8, 0.24)
	return bolt


func spawn_player_prism_bolt(start_pos: Vector2, dir: Vector2) -> Dictionary:
	var node := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.40
	sm.height = 0.80
	node.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.90, 0.34)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.82, 0.22)
	mat.emission_energy_multiplier = 3.2
	node.set_surface_override_material(0, mat)
	node.position = Vector3(start_pos.x, start_pos.y, 0.2)
	if projectiles_root != null:
		projectiles_root.add_child(node)

	var entry := {
		"pos": start_pos,
		"dir": dir.normalized(),
		"speed": PRISM_BOLT_SPEED,
		"bounces_left": 2,
		"max_bounces_cap": 4,
		"life": 3.4,
		"pierced_ids": [] as Array[int],
		"hit_boss": false,
		"node": node,
		"mat": mat,
	}
	active_player_bolts.append(entry)
	return entry


func _clear_aim_freeze() -> void:
	aim_freeze_active = false
	aim_timer = 0.0
	aim_require_lb_release = false
	Engine.time_scale = 1.0
	_hide_preview_visuals()


func _compute_default_prism_aim() -> Vector2:
	if player != null and boss != null and not boss.is_defeated:
		var d := Vector2(boss.global_position.x - player.global_position.x, boss.global_position.y - player.global_position.y)
		if d.length_squared() > 0.01:
			return d.normalized()
	return Vector2.RIGHT


## ── 悬浮晶核逻辑（5 颗：穿晶不毁，B+RB 撞碎 6 HP 清弹返 50% 蓝，6.5s 重生）──
func smash_crystal_by_jet_ball(idx: int) -> bool:
	if idx < 0 or idx >= crystals.size() or not bool(crystals[idx]["active"]):
		return false
	var c: Dictionary = crystals[idx]
	var cpos: Vector2 = c["pos"]
	c["active"] = false
	c["respawn_timer"] = CRYSTAL_RESPAWN_DURATION
	if c["node"] != null:
		(c["node"] as Node3D).visible = false

	# 1. 清空附近敌方碎星弹
	var cleared_count: int = 0
	for i in range(active_shards.size() - 1, -1, -1):
		var s: Dictionary = active_shards[i]
		if not bool(s["reflected"]) and cpos.distance_to(s["pos"]) <= CRYSTAL_SMASH_CLEAR_RADIUS:
			_free_proj_node(s)
			active_shards.remove_at(i)
			cleared_count += 1

	# 2. 返还 50% 普通能量！
	if player != null:
		var refund: float = player.max_normal_energy * CRYSTAL_SMASH_ENERGY_REFUND_RATIO
		player.normal_energy = minf(player.max_normal_energy, player.normal_energy + refund)
		if player.energy_exhausted and player.normal_energy > 0.0:
			player.energy_exhausted = false
			player.is_regenerating = false
		player.stats_changed.emit()

	# 3. 炸伤 Boss 6 HP！
	var dealt: int = 0
	if boss != null and not boss.is_defeated:
		dealt = boss.apply_damage_with_phase_lock(BossBilliards.CRYSTAL_SMASH_DMG, &"crystal_smash")
	last_crystal_smash_damage = dealt

	_spawn_ring_burst(Vector3(cpos.x, cpos.y, 0.25), Color(0.98, 0.88, 0.36), 4.6, 0.42)
	_play_sfx(1240.0, 320.0, 0.36, 7.5, 0.42)
	_on_camera_shake(0.24, 0.16)
	_show_toast("晶核爆碎！-%d HP · 清弹×%d · 返还 50%% 能量！" % [dealt, cleared_count], Color(1.0, 0.90, 0.32))
	return true


func _step_crystals(delta: float) -> void:
	for i in range(crystals.size()):
		var c: Dictionary = crystals[i]
		if bool(c["active"]):
			if c["node"] != null:
				var bob_y: float = sin(_anim_time * 2.0 + float(i) * 1.3) * 0.22
				(c["node"] as Node3D).position = Vector3(c["pos"].x, c["pos"].y + bob_y, 0.0)
				(c["node"] as Node3D).rotation.y += 1.1 * delta
		else:
			var t: float = float(c["respawn_timer"]) - delta
			c["respawn_timer"] = t
			if t <= 0.0:
				c["active"] = true
				if c["node"] != null:
					(c["node"] as Node3D).visible = true
					_spawn_ring_burst(Vector3(c["pos"].x, c["pos"].y, 0.2), Color(0.56, 0.96, 1.0), 1.8, 0.30)


## ── Boss 招式回调与投射物推进 ──
func _on_shard_volley_requested(origin: Vector3, directions: Array[Vector2], speed: float, tag: StringName) -> void:
	for d in directions:
		spawn_shard(Vector2(origin.x, origin.y), d, speed, tag)


func spawn_shard(start_pos: Vector2, dir: Vector2, speed: float, tag: StringName = &"shard_fan") -> Dictionary:
	var node := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.76, 0.20, 0.14)
	node.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.62, 0.98, 1.0)
	node.set_surface_override_material(0, mat)
	node.position = Vector3(start_pos.x, start_pos.y, 0.18)
	node.rotation.z = atan2(dir.y, dir.x)
	if projectiles_root != null:
		projectiles_root.add_child(node)
	var entry := {
		"pos": start_pos,
		"dir": dir.normalized(),
		"speed": speed,
		"life": 3.4,
		"reflected": false,
		"pierced_crystal": false,
		"tag": tag,
		"node": node,
		"mat": mat,
	}
	active_shards.append(entry)
	return entry


func _try_chain_deflect_shards(p_pos: Vector2) -> void:
	var deflected_any: bool = false
	for s in active_shards:
		if bool(s["reflected"]):
			continue
		if p_pos.distance_to(s["pos"]) <= 2.35:
			deflect_shard(s, p_pos)
			deflected_any = true
	if deflected_any:
		_chain_parry_buffer = CHAIN_PARRY_BUFFER_DUR
		if player != null:
			player._parry_whiff_recovery_timer = 0.0
			player._parry_cooldown_timer = 0.0


func deflect_shard(s: Dictionary, from_pos: Vector2) -> void:
	if bool(s["reflected"]):
		return
	s["reflected"] = true
	s["speed"] = SHARD_DEFLECT_SPEED
	s["life"] = 2.8
	_chain_parry_combo += 1

	var aim_2d: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_down", &"move_up")
	var out_dir: Vector2
	if aim_2d.length_squared() > 0.04:
		out_dir = aim_2d.normalized()
	elif boss != null and not boss.is_defeated:
		var to_boss := Vector2(boss.global_position.x - from_pos.x, boss.global_position.y - from_pos.y)
		out_dir = to_boss.normalized() if to_boss.length_squared() > 0.01 else Vector2.RIGHT
	else:
		out_dir = -(s["dir"] as Vector2)

	s["dir"] = out_dir
	var mat: StandardMaterial3D = s["mat"]
	if mat != null:
		mat.albedo_color = Color(1.0, 0.94, 0.36)
	var node: MeshInstance3D = s["node"]
	if node != null:
		node.rotation.z = atan2(out_dir.y, out_dir.x)
		node.scale = Vector3(1.3, 1.3, 1.0)
	var pitch: float = 960.0 + float(mini(_chain_parry_combo, 8)) * 95.0
	_play_sfx(pitch, pitch * 1.15, 0.12, 22.0, 0.34)
	if player != null:
		player._refill_normal_energy(8.0)


func _on_prism_bolt_requested(origin: Vector3, dir: Vector3, speed: float) -> void:
	var proj := EnemyProjectile.new()
	proj.name = "PrismBoltOrb_%d" % Time.get_ticks_msec()
	proj.can_swallow = true
	proj.owner_enemy = boss
	proj.hit_source = &"prism_bolt"
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.44
	col.shape = sph
	proj.add_child(col)
	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var sm := SphereMesh.new()
	sm.radius = 0.42
	sm.height = 0.84
	orb.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.82, 0.24)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.16)
	mat.emission_energy_multiplier = 3.0
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)
	# ★ 主反击醒目标识：脉动金色光环 + [LB] 浮标，让玩家一眼认出头号反击金球！
	var catch_ring := MeshInstance3D.new()
	catch_ring.name = "CatchRing"
	var crt := TorusMesh.new()
	crt.inner_radius = 0.62
	crt.outer_radius = 0.72
	crt.rings = 28
	crt.ring_segments = 8
	catch_ring.mesh = crt
	catch_ring.rotation.x = PI * 0.5
	var cr_mat := StandardMaterial3D.new()
	cr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cr_mat.albedo_color = Color(1.0, 0.92, 0.34, 0.88)
	catch_ring.set_surface_override_material(0, cr_mat)
	proj.add_child(catch_ring)
	var lb_tag := Label3D.new()
	lb_tag.name = "LBHint"
	lb_tag.text = "[LB]"
	lb_tag.position = Vector3(0.0, 0.88, 0.25)
	lb_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb_tag.no_depth_test = true
	lb_tag.font_size = 34
	lb_tag.pixel_size = 0.011
	lb_tag.modulate = Color(1.0, 0.94, 0.38)
	lb_tag.outline_size = 7
	lb_tag.outline_modulate = Color(0.05, 0.04, 0.08, 0.96)
	if _sys_font != null:
		lb_tag.font = _sys_font
	proj.add_child(lb_tag)
	add_child(proj)
	proj.global_position = origin
	proj.velocity = dir.normalized() * speed
	active_incoming_prism_orb = proj


func _on_anchor_heavy_requested(origin: Vector3, dir: Vector3, speed: float) -> void:
	spawn_heavy_anchor_core(Vector2(origin.x, origin.y), Vector2(dir.x, dir.y), speed)


func spawn_heavy_anchor_core(start_pos: Vector2, dir: Vector2, speed: float) -> Dictionary:
	var node := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.56
	sm.height = 1.12
	sm.radial_segments = 10
	sm.rings = 6
	node.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.08, 0.14)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.20, 0.16)
	mat.emission_energy_multiplier = 2.6
	node.set_surface_override_material(0, mat)
	node.position = Vector3(start_pos.x, start_pos.y, 0.22)
	if projectiles_root != null:
		projectiles_root.add_child(node)
	var entry := {
		"pos": start_pos,
		"dir": dir.normalized(),
		"speed": speed,
		"life": 3.4,
		"reflected": false,
		"node": node,
		"mat": mat,
	}
	active_heavy_anchors.append(entry)
	return entry


func _try_heavy_parry_obsidian_anchors(p_pos: Vector2) -> void:
	for a in active_heavy_anchors:
		if bool(a["reflected"]):
			continue
		if p_pos.distance_to(a["pos"]) <= 3.1:
			reflect_heavy_anchor(a)


func reflect_heavy_anchor(a: Dictionary) -> void:
	if bool(a["reflected"]):
		return
	a["reflected"] = true
	a["speed"] = HEAVY_ANCHOR_RETURN_SPEED
	a["life"] = 2.8
	if boss != null and not boss.is_defeated:
		var to_boss := Vector2(boss.global_position.x - a["pos"].x, boss.global_position.y - a["pos"].y)
		a["dir"] = to_boss.normalized() if to_boss.length_squared() > 0.01 else Vector2.RIGHT
	else:
		a["dir"] = -(a["dir"] as Vector2)
	var mat: StandardMaterial3D = a["mat"]
	if mat != null:
		mat.emission = Color(1.0, 0.88, 0.24)
		mat.emission_energy_multiplier = 4.0
	if player != null:
		player._consume_parry_success()
		player.gain_overcharge(1)
		player._refill_normal_energy(player.max_normal_energy)
	_play_sfx(220.0, 96.0, 0.36, 6.0, 0.48)
	_on_camera_shake(0.28, 0.18)
	_show_toast("当——！B+LB 重锚 28 m/s 反轰飞蛾！", Color(1.0, 0.86, 0.26))


func _step_shards(delta: float) -> void:
	var p_pos := Vector2(player.global_position.x, player.global_position.y) if player != null else Vector2(999, 999)
	var b_pos := Vector2(boss.global_position.x, boss.global_position.y) if boss != null else Vector2(999, 999)

	for i in range(active_shards.size() - 1, -1, -1):
		var s: Dictionary = active_shards[i]
		s["life"] = float(s["life"]) - delta
		var pos: Vector2 = s["pos"]
		var d: Vector2 = s["dir"]
		pos += d * float(s["speed"]) * delta
		s["pos"] = pos
		if s["node"] != null:
			(s["node"] as Node3D).position = Vector3(pos.x, pos.y, 0.18)

		var remove: bool = float(s["life"]) <= 0.0 or not _is_inside_octagon(pos, 0.1)

		if not remove and bool(s["reflected"]):
			# 检查是否穿过悬浮晶核（1 HP → 4 HP！）
			if not bool(s["pierced_crystal"]):
				for ci in range(crystals.size()):
					if bool(crystals[ci]["active"]) and pos.distance_to(crystals[ci]["pos"]) <= CRYSTAL_RADIUS + 0.35:
						s["pierced_crystal"] = true
						var mat: StandardMaterial3D = s["mat"]
						if mat != null:
							mat.albedo_color = Color(0.56, 1.0, 0.96)
						_spawn_ring_burst(Vector3(crystals[ci]["pos"].x, crystals[ci]["pos"].y, 0.22), Color(0.52, 1.0, 0.94), 1.5, 0.22)
						break
			# 命中 Boss
			if boss != null and not boss.is_defeated and pos.distance_to(b_pos) <= 1.55:
				var dmg: int = BossBilliards.SHARD_CRYSTAL_DMG if bool(s["pierced_crystal"]) else BossBilliards.SHARD_DIRECT_DMG
				last_shard_damage = boss.apply_damage_with_phase_lock(dmg, &"shard_deflect_crystal" if bool(s["pierced_crystal"]) else &"shard_deflect")
				_play_sfx(1320.0 if dmg == 4 else 880.0, 620.0, 0.14, 16.0, 0.28)
				remove = true
		elif not remove:
			if player != null and pos.distance_to(p_pos) <= 0.85:
				if player._parry_window_timer > 0.0 or _chain_parry_buffer > 0.0:
					deflect_shard(s, p_pos)
				else:
					player.take_damage(1, Vector3(d.x, d.y, 0.0), &"shard")
					remove = true

		if remove:
			_free_proj_node(s)
			active_shards.remove_at(i)


func _step_player_prism_bolts(delta: float) -> void:
	var b_pos := Vector2(boss.global_position.x, boss.global_position.y) if boss != null else Vector2(999, 999)
	for i in range(active_player_bolts.size() - 1, -1, -1):
		var bolt: Dictionary = active_player_bolts[i]
		bolt["life"] = float(bolt["life"]) - delta
		var pos: Vector2 = bolt["pos"]
		var d: Vector2 = bolt["dir"]
		var step_dist: float = float(bolt["speed"]) * delta
		var substeps: int = clampi(int(ceilf(step_dist / 0.25)), 1, 8)
		var sub_step: float = step_dist / float(substeps)
		var remove: bool = float(bolt["life"]) <= 0.0
		var pierced: Array[int] = bolt["pierced_ids"]

		for _sub in range(substeps):
			if remove:
				break
			pos += d * sub_step
			# 反射检查（8 面八角墙 + 4 面 45° 银铜角镜）
			for pl in _chamber_planes:
				var n: Vector2 = pl["normal"]
				var pt: Vector2 = pl["point"]
				var sd: float = (pos - pt).dot(n)
				if sd < 0.28:
					if int(bolt["bounces_left"]) > 0 and d.dot(n) < 0.0:
						bolt["bounces_left"] = int(bolt["bounces_left"]) - 1
						pos += n * (0.28 - sd)
						d = (d - 2.0 * d.dot(n) * n).normalized()
						_spawn_ring_burst(Vector3(pos.x, pos.y, 0.22), Color(0.84, 0.96, 1.0), 1.4, 0.20)
						_play_sfx(1100.0, 1480.0, 0.12, 18.0, 0.30)
					else:
						remove = true
					break
			# 穿晶检查（递增伤害 4 → 9 → 14 → 18 HP + 增加反射余量！）
			for ci in range(crystals.size()):
				if not bool(crystals[ci]["active"]) or pierced.has(ci):
					continue
				if pos.distance_to(crystals[ci]["pos"]) <= CRYSTAL_RADIUS + 0.35:
					pierced.append(ci)
					bolt["bounces_left"] = mini(int(bolt["max_bounces_cap"]), int(bolt["bounces_left"]) + 1)
					var mat: StandardMaterial3D = bolt["mat"]
					if mat != null:
						mat.emission = _color_for_pierce_count(pierced.size())
						mat.emission_energy_multiplier = 3.6 + float(pierced.size()) * 0.5
					_spawn_ring_burst(Vector3(crystals[ci]["pos"].x, crystals[ci]["pos"].y, 0.24), _color_for_pierce_count(pierced.size()), 2.1, 0.28)
					_play_sfx(660.0 + float(pierced.size()) * 220.0, 990.0 + float(pierced.size()) * 220.0, 0.18, 12.0, 0.36)
			# 命中 Boss
			if not remove and boss != null and not boss.is_defeated and pos.distance_to(b_pos) <= 1.65:
				var c_cnt: int = pierced.size()
				var dmg: int = get_prism_damage_for_crystals(c_cnt)
				var dealt: int = boss.apply_damage_with_phase_lock(dmg, &"prism_bolt_snipe")
				last_prism_damage = dmg
				if c_cnt >= 3 and not boss.is_defeated and boss.state != BossBilliards.BossState.PHASE_TRANSITION:
					boss.apply_stun(BossBilliards.PRISM_3PLUS_STUN, Vector3(d.x, d.y, 0.0))
				_spawn_ring_burst(Vector3(pos.x, pos.y, 0.28), _color_for_pierce_count(c_cnt), 2.4 + float(c_cnt) * 0.9, 0.42)
				_on_camera_shake(0.18 + float(c_cnt) * 0.08, 0.18)
				_on_hitstop(0.05 if c_cnt >= 2 else 0.03)
				if c_cnt >= 3:
					_show_toast("★ 三晶贯镜大破！！-%d HP + 2.0s 大晕！！" % dealt, Color(1.0, 0.92, 0.30))
				else:
					_show_toast("棱弹穿晶×%d！-%d HP！" % [c_cnt, dealt], _color_for_pierce_count(c_cnt))
				remove = true

		bolt["pos"] = pos
		bolt["dir"] = d
		if bolt["node"] != null:
			(bolt["node"] as Node3D).position = Vector3(pos.x, pos.y, 0.2)
		if remove:
			_free_proj_node(bolt)
			active_player_bolts.remove_at(i)


func _step_heavy_anchors(delta: float) -> void:
	var p_pos := Vector2(player.global_position.x, player.global_position.y) if player != null else Vector2(999, 999)
	var b_pos := Vector2(boss.global_position.x, boss.global_position.y) if boss != null else Vector2(999, 999)
	for i in range(active_heavy_anchors.size() - 1, -1, -1):
		var a: Dictionary = active_heavy_anchors[i]
		a["life"] = float(a["life"]) - delta
		var pos: Vector2 = a["pos"]
		var d: Vector2 = a["dir"]
		pos += d * float(a["speed"]) * delta
		a["pos"] = pos
		if a["node"] != null:
			(a["node"] as Node3D).position = Vector3(pos.x, pos.y, 0.22)
			(a["node"] as Node3D).rotation.z += 6.0 * delta

		var remove: bool = float(a["life"]) <= 0.0 or not _is_inside_octagon(pos, 0.15)
		if not remove and bool(a["reflected"]):
			if boss != null and not boss.is_defeated and pos.distance_to(b_pos) <= 1.75:
				var dealt: int = boss.apply_damage_with_phase_lock(BossBilliards.HEAVY_ANCHOR_DMG, &"heavy_anchor_return")
				last_anchor_return_damage = dealt
				boss.shatter_crystal_shield()
				if not boss.is_defeated and boss.state != BossBilliards.BossState.PHASE_TRANSITION:
					boss.apply_stun(BossBilliards.HEAVY_ANCHOR_STUN, Vector3(d.x, d.y, 0.0))
				_spawn_ring_burst(Vector3(pos.x, pos.y, 0.30), Color(1.0, 0.80, 0.22), 4.4, 0.44)
				_on_camera_shake(0.32, 0.22)
				_on_hitstop(0.06)
				_show_toast("黑曜重锚轰心！！-%d HP + 碎盾 + 2.2s 大晕！！" % dealt, Color(1.0, 0.84, 0.26))
				remove = true
		elif not remove:
			if player != null and pos.distance_to(p_pos) <= 1.15:
				if player.get_active_parry_tier() == &"heavy" and player._parry_window_timer > 0.0:
					reflect_heavy_anchor(a)
				else:
					player.take_damage(1, Vector3(d.x, d.y, 0.0), &"heavy_anchor")
					remove = true

		if remove:
			_free_proj_node(a)
			active_heavy_anchors.remove_at(i)


## ── Boss 10° 聚光扫射幕（整片扇区提前闪烁预警 + 最多 5 次反射逐次衰减，变弱后无害！）──
func _on_beam_sweep_updated(active: bool, telegraph: bool, origin: Vector2, dir: Vector2) -> void:
	if not active and not telegraph:
		_current_beam_segments.clear()
		_hide_beam_visuals()
		return
	var start_ang: float = boss.beam_start_angle if boss != null else atan2(dir.y, dir.x)
	var end_ang: float = boss.beam_end_angle if boss != null else start_ang
	var tele_prog: float = boss.beam_telegraph_progress if boss != null else 0.0
	_update_beam_sector_visuals(origin, start_ang, end_ang, active, telegraph, tele_prog)

	# 延长总长至 96m、最多反射 5 次；每次反射变细变淡，第 3 次起变为无害余波光束
	var ray: Dictionary = trace_optical_ray(origin, dir, BEAM_MAX_BOUNCES, BEAM_MAX_LEN, false)
	var pts: Array = ray["points"]
	_current_beam_segments.clear()
	for i in range(pts.size() - 1):
		var is_lethal: bool = (i <= BEAM_LETHAL_BOUNCES)
		_current_beam_segments.append({
			"a": pts[i],
			"b": pts[i + 1],
			"active": active,
			"bounce_idx": i,
			"lethal": is_lethal,
		})

	const SEG_WIDTHS: Array[float] = [1.15, 0.85, 0.58, 0.36, 0.24, 0.16]
	const SEG_ALPHAS: Array[float] = [0.96, 0.76, 0.54, 0.30, 0.18, 0.10]

	for i in range(_beam_seg_pool.size()):
		if i < _current_beam_segments.size():
			var seg_data: Dictionary = _current_beam_segments[i]
			var a: Vector2 = seg_data["a"]
			var b: Vector2 = seg_data["b"]
			var is_lethal: bool = bool(seg_data["lethal"])
			var diff: Vector2 = b - a
			var len_seg: float = maxf(0.1, diff.length())
			var mid: Vector2 = (a + b) * 0.5
			var seg_mesh: MeshInstance3D = _beam_seg_pool[i]
			var idx: int = mini(i, SEG_WIDTHS.size() - 1)
			var w: float = SEG_WIDTHS[idx] * (0.28 if telegraph else 1.0)
			var alpha: float = SEG_ALPHAS[idx] * (0.55 if telegraph else 1.0)
			if i < _beam_seg_mats.size():
				var col: Color
				if is_lethal:
					var fade_t: float = float(i) / float(maxi(1, BEAM_LETHAL_BOUNCES))
					col = Color(1.0, 0.94, 0.62).lerp(Color(1.0, 0.74, 0.28), fade_t)
					# 有伤害段带细微高频闪烁，与无害淡青余波一眼区分
					if not telegraph:
						alpha *= lerpf(0.88, 1.0, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * 14.0 * TAU))
				else:
					col = Color(0.76, 0.92, 0.98)
				col.a = alpha
				_beam_seg_mats[i].albedo_color = col
			seg_mesh.visible = true
			seg_mesh.position = Vector3(mid.x, mid.y, 0.16 - float(i) * 0.004)
			seg_mesh.rotation.z = atan2(diff.y, diff.x)
			seg_mesh.scale = Vector3(len_seg, w, 1.0)
		else:
			_beam_seg_pool[i].visible = false

	var b_pts: Array = ray["bounce_points"]
	for i in range(_beam_bounce_dots.size()):
		if i < b_pts.size():
			var dot_scale: float = maxf(0.32, 1.0 - float(i) * 0.16)
			_beam_bounce_dots[i].visible = true
			_beam_bounce_dots[i].position = Vector3((b_pts[i] as Vector2).x, (b_pts[i] as Vector2).y, 0.22)
			_beam_bounce_dots[i].scale = Vector3.ONE * dot_scale
			if i < _beam_dot_mats.size():
				var dcol: Color = Color(1.0, 0.90, 0.48) if (i < BEAM_LETHAL_BOUNCES) else Color(0.74, 0.92, 0.98)
				dcol.a = maxf(0.18, (0.92 - float(i) * 0.16) * (0.6 if telegraph else 1.0))
				_beam_dot_mats[i].albedo_color = dcol
		else:
			_beam_bounce_dots[i].visible = false


func _update_beam_sector_visuals(origin: Vector2, start_ang: float, end_ang: float, active: bool, telegraph: bool, tele_prog: float) -> void:
	if _beam_sector_mesh == null or _beam_sector_imm == null:
		return
	if absf(end_ang - start_ang) < 0.001:
		_beam_sector_mesh.visible = false
		if _beam_edge_start != null:
			_beam_edge_start.visible = false
		if _beam_edge_end != null:
			_beam_edge_end.visible = false
		return

	const SECTOR_STEPS: int = 24
	var rim_pts: Array[Vector2] = []
	for i in range(SECTOR_STEPS + 1):
		var t: float = float(i) / float(SECTOR_STEPS)
		var ang: float = lerpf(start_ang, end_ang, t)
		var d := Vector2(cos(ang), sin(ang))
		var r: Dictionary = trace_optical_ray(origin, d, 0, BEAM_MAX_LEN, false)
		var r_pts: Array = r["points"]
		var end_pt: Vector2 = r_pts[r_pts.size() - 1] if r_pts.size() >= 2 else (origin + d * 24.0)
		rim_pts.append(end_pt)

	_beam_sector_imm.clear_surfaces()
	_beam_sector_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var o3 := Vector3(origin.x, origin.y, 0.08)
	for i in range(rim_pts.size() - 1):
		var p1: Vector2 = rim_pts[i]
		var p2: Vector2 = rim_pts[i + 1]
		_beam_sector_imm.surface_add_vertex(o3)
		_beam_sector_imm.surface_add_vertex(Vector3(p1.x, p1.y, 0.08))
		_beam_sector_imm.surface_add_vertex(Vector3(p2.x, p2.y, 0.08))
	_beam_sector_imm.surface_end()
	_beam_sector_mesh.visible = true

	if _beam_sector_mat != null:
		if telegraph:
			# 预警阶段整片扇区明显闪烁，临近发射逐渐加速闪亮并偏暖橙提醒玩家快避开
			var pulse_hz: float = lerpf(4.0, 11.0, tele_prog)
			var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * pulse_hz * TAU)
			var base_col: Color = Color(1.0, 0.78, 0.22).lerp(Color(1.0, 0.36, 0.16), tele_prog)
			base_col.a = lerpf(0.14, 0.34, pulse) + 0.06 * tele_prog
			_beam_sector_mat.albedo_color = base_col
		else:
			# 扫射中保留淡扇区底影，方便看清扫射终点边界
			_beam_sector_mat.albedo_color = Color(1.0, 0.68, 0.22, 0.10)

	if _beam_edge_mat != null:
		if telegraph:
			var edge_pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * 8.0 * TAU)
			_beam_edge_mat.albedo_color = Color(1.0, 0.90, 0.36, lerpf(0.62, 0.96, edge_pulse))
		else:
			_beam_edge_mat.albedo_color = Color(1.0, 0.80, 0.34, 0.38)

	_place_sector_edge_mesh(_beam_edge_start, origin, rim_pts[0])
	_place_sector_edge_mesh(_beam_edge_end, origin, rim_pts[rim_pts.size() - 1])


func _place_sector_edge_mesh(edge_mesh: MeshInstance3D, origin: Vector2, tip: Vector2) -> void:
	if edge_mesh == null:
		return
	var diff: Vector2 = tip - origin
	var seg_len: float = maxf(0.1, diff.length())
	var mid: Vector2 = (origin + tip) * 0.5
	edge_mesh.visible = true
	edge_mesh.position = Vector3(mid.x, mid.y, 0.12)
	edge_mesh.rotation.z = atan2(diff.y, diff.x)
	edge_mesh.scale = Vector3(seg_len, 1.0, 1.0)


func _check_beam_player_hit() -> void:
	if _beam_hit_cd > 0.0 or _current_beam_segments.is_empty() or player == null:
		return
	var p_pos := Vector2(player.global_position.x, player.global_position.y)
	for seg in _current_beam_segments:
		if not bool(seg["active"]) or not bool(seg.get("lethal", true)):
			continue
		var d: float = _point_to_segment_dist(p_pos, seg["a"], seg["b"])
		if d <= 0.56:
			_beam_hit_cd = 0.65
			player.take_damage(1, Vector3(0.0, 0.5, 0.0), &"prism_beam")
			return


func _point_to_segment_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var l2: float = ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _is_inside_octagon(p: Vector2, pad: float = 0.0) -> bool:
	for pl in _chamber_planes:
		if (p - (pl["point"] as Vector2)).dot(pl["normal"] as Vector2) < pad:
			return false
	return true


## ── R 秒重打 / T 逃跑脱战 ──
func full_retry_reset() -> void:
	_clear_aim_freeze()
	Engine.time_scale = 1.0
	vacuum_cycle_enabled = false
	vacuum_phase = false
	chamber_gravity_ratio = 0.0
	atmosphere_timer = AIR_PHASE_DURATION
	valve_cooldown_timer = 0.0
	last_prism_damage = 0
	last_shard_damage = 0
	last_crystal_smash_damage = 0
	last_anchor_return_damage = 0
	_chain_parry_buffer = 0.0
	_chain_parry_combo = 0
	_escape_grace_timer = 0.6
	_clear_all_projectiles()
	_hide_beam_visuals()
	_current_beam_segments.clear()
	for c in crystals:
		c["active"] = true
		c["respawn_timer"] = 0.0
		if c["node"] != null:
			(c["node"] as Node3D).visible = true
	if player != null:
		player.reset_for_playground(PLAYER_SPAWN_POS)
		player.gravity_strength = 0.0
		player.gravity_dir = Vector3.ZERO
		player.set_in_vacuum(false)
	if boss != null:
		boss.force_retry_reset()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已秒重置！108/108 P1 · 八角光学舱就绪", Color(0.56, 0.96, 1.0))


func escape_reset() -> void:
	_clear_aim_freeze()
	Engine.time_scale = 1.0
	_escape_grace_timer = 0.8
	_clear_all_projectiles()
	_hide_beam_visuals()
	_current_beam_segments.clear()
	if player != null:
		player.reset_for_playground(PLAYER_SPAWN_POS)
		player.gravity_strength = 0.0
		player.gravity_dir = Vector3.ZERO
		player.set_in_vacuum(false)
	if boss != null:
		boss.on_escape_reset()
	if boss == null or not boss.permanently_defeated:
		vacuum_cycle_enabled = false
		vacuum_phase = false
		atmosphere_timer = AIR_PHASE_DURATION
		valve_cooldown_timer = 0.0
	_refresh_player_hud()
	_refresh_boss_hud()
	if boss != null and boss.permanently_defeated:
		_show_toast("已回满血（司镜棱翁已星环致礼，不会复活）", Color(0.98, 0.94, 0.72))
	else:
		_show_toast("已从高位退门脱战并回满血（D-32）", Color(0.56, 0.96, 1.0))


func _clear_all_projectiles() -> void:
	for s in active_shards:
		_free_proj_node(s)
	active_shards.clear()
	for b in active_player_bolts:
		_free_proj_node(b)
	active_player_bolts.clear()
	for a in active_heavy_anchors:
		_free_proj_node(a)
	active_heavy_anchors.clear()
	active_incoming_prism_orb = null
	for p in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		p.queue_free()


func _free_proj_node(entry: Dictionary) -> void:
	if entry.get("node") != null and is_instance_valid(entry["node"]):
		(entry["node"] as Node).queue_free()


func _on_escape_zone_entered(body: Node3D) -> void:
	if _escape_grace_timer > 0.0:
		return
	if body == player:
		escape_reset()


## ── 建构八角星核共振舱、5 颗八面体晶核、2 手轮阀、6 抓钩锚柱 ──
func _build_chamber_decor() -> void:
	if chamber_decor_root == null:
		return
	_backdrop_mat = StandardMaterial3D.new()
	_backdrop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_backdrop_mat.albedo_color = Color(0.024, 0.036, 0.072)

	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(28.4, 16.4, 0.25)
	back.mesh = bm
	back.position = Vector3(0.0, 8.0, -2.1)
	back.set_surface_override_material(0, _backdrop_mat)
	chamber_decor_root.add_child(back)

	# 星空点缀（极简小星点，营造深空星核观测舱氛围）
	var star_mat := StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.albedo_color = Color(0.86, 0.92, 1.0)
	for i in range(42):
		var star := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var sr: float = 0.05 + float(i % 4) * 0.022
		sm.radius = sr
		sm.height = sr * 2.0
		star.mesh = sm
		var sx: float = sin(float(i) * 12.9898) * 12.4
		var sy: float = 8.0 + cos(float(i) * 78.233) * 6.8
		star.position = Vector3(sx, sy, -1.92)
		star.set_surface_override_material(0, star_mat)
		chamber_decor_root.add_child(star)

	# 青铜浑天星环底纹
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(0.76, 0.62, 0.34, 0.22)
	for r in [3.2, 6.2]:
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = r - 0.04
		t.outer_radius = r + 0.04
		t.rings = 64
		t.ring_segments = 6
		ring.mesh = t
		ring.position = Vector3(0.0, 8.0, -1.85)
		ring.rotation.x = PI * 0.5
		ring.set_surface_override_material(0, ring_mat)
		chamber_decor_root.add_child(ring)

	# 4 面银铜角镜高光反射饰条（清晰提示「此面可双向折返！」）
	var mirror_trim_mat := StandardMaterial3D.new()
	mirror_trim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mirror_trim_mat.albedo_color = Color(0.72, 0.94, 1.0)
	for spec in [
		{"pos": Vector3(-11.9, 13.9, 0.2), "rot": 0.785398},
		{"pos": Vector3(11.9, 13.9, 0.2), "rot": -0.785398},
		{"pos": Vector3(-11.9, 2.1, 0.2), "rot": -0.785398},
		{"pos": Vector3(11.9, 2.1, 0.2), "rot": 0.785398},
	]:
		var strip := MeshInstance3D.new()
		var sbm := BoxMesh.new()
		sbm.size = Vector3(5.94, 0.16, 1.35)
		strip.mesh = sbm
		strip.position = spec["pos"]
		strip.rotation.z = float(spec["rot"])
		strip.set_surface_override_material(0, mirror_trim_mat)
		chamber_decor_root.add_child(strip)


func _build_crystals() -> void:
	if crystals_root == null:
		return
	crystals.clear()
	var porcelain_mat := StandardMaterial3D.new()
	porcelain_mat.albedo_color = Color(0.95, 0.97, 1.0)
	porcelain_mat.roughness = 0.18
	porcelain_mat.emission_enabled = true
	porcelain_mat.emission = Color(0.46, 0.92, 1.0)
	porcelain_mat.emission_energy_multiplier = 0.65

	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.94, 0.76, 0.30)
	gold_mat.metallic = 0.85
	gold_mat.roughness = 0.22

	for i in range(CRYSTAL_SPOTS.size()):
		var pos: Vector2 = CRYSTAL_SPOTS[i]
		var node := Node3D.new()
		node.name = "ResonanceCrystal_%d" % i
		node.position = Vector3(pos.x, pos.y, 0.0)
		crystals_root.add_child(node)

		# 悬浮八面体瓷白晶核（由上下 4 面棱锥 / 4 边低面球体组成！）
		var oct := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = CRYSTAL_RADIUS * 0.84
		sm.height = CRYSTAL_RADIUS * 2.1
		sm.radial_segments = 4
		sm.rings = 1
		oct.mesh = sm
		oct.set_surface_override_material(0, porcelain_mat)
		node.add_child(oct)

		var ring := MeshInstance3D.new()
		var rt := TorusMesh.new()
		rt.inner_radius = CRYSTAL_RADIUS * 0.88
		rt.outer_radius = CRYSTAL_RADIUS * 1.02
		rt.rings = 16
		rt.ring_segments = 6
		ring.mesh = rt
		ring.rotation.x = PI * 0.5
		ring.set_surface_override_material(0, gold_mat)
		node.add_child(ring)

		crystals.append({
			"id": i,
			"pos": pos,
			"active": true,
			"respawn_timer": 0.0,
			"node": node,
		})


func _build_valves() -> void:
	if valves_root == null:
		return
	valves.clear()
	var copper_mat := StandardMaterial3D.new()
	copper_mat.albedo_color = Color(0.84, 0.52, 0.28)
	copper_mat.metallic = 0.82
	copper_mat.roughness = 0.30

	for i in range(VALVE_POSITIONS.size()):
		var pos: Vector2 = VALVE_POSITIONS[i]
		var node := Node3D.new()
		node.name = "PressurizeValve_%d" % i
		node.position = Vector3(pos.x, pos.y, 0.0)
		valves_root.add_child(node)

		var wheel := MeshInstance3D.new()
		var wt := TorusMesh.new()
		wt.inner_radius = 0.58
		wt.outer_radius = 0.74
		wt.rings = 24
		wt.ring_segments = 8
		wheel.mesh = wt
		wheel.rotation.x = PI * 0.5
		wheel.set_surface_override_material(0, copper_mat)
		node.add_child(wheel)

		for spoke_i in range(2):
			var sp := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.26, 0.14, 0.14)
			sp.mesh = bm
			sp.rotation.z = float(spoke_i) * PI * 0.5
			sp.set_surface_override_material(0, copper_mat)
			node.add_child(sp)

		var status_mat := StandardMaterial3D.new()
		status_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		status_mat.albedo_color = Color(0.42, 1.0, 0.80)
		var core := MeshInstance3D.new()
		var cm := SphereMesh.new()
		cm.radius = 0.28
		cm.height = 0.56
		core.mesh = cm
		core.set_surface_override_material(0, status_mat)
		node.add_child(core)

		var lbl := Label3D.new()
		lbl.text = "手轮阀(X/Y)"
		lbl.position = Vector3(0.0, 1.15, 0.25)
		lbl.font_size = 24
		lbl.pixel_size = 0.011
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.modulate = Color(0.62, 1.0, 0.82)
		if _sys_font != null:
			lbl.font = _sys_font
		node.add_child(lbl)

		valves.append({
			"id": i,
			"pos": pos,
			"wheel": wheel,
			"status_mat": status_mat,
			"label": lbl,
		})


func _build_grapple_anchors() -> void:
	if anchors_root == null:
		return
	grapple_anchors.clear()
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.28, 0.24, 0.22)
	pillar_mat.metallic = 0.72
	pillar_mat.roughness = 0.44

	for i in range(GRAPPLE_ANCHOR_POSITIONS.size()):
		var pos: Vector3 = GRAPPLE_ANCHOR_POSITIONS[i]
		var anchor := GrappleAnchor.new()
		anchor.name = "GrappleAnchor_%d" % i
		anchor.position = pos
		anchors_root.add_child(anchor)
		grapple_anchors.append(anchor)

		var pillar := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.16
		pm.bottom_radius = 0.20
		pm.height = 2.0
		pillar.mesh = pm
		pillar.position = Vector3(pos.x, pos.y, -1.05)
		pillar.rotation.x = PI * 0.5
		pillar.set_surface_override_material(0, pillar_mat)
		anchors_root.add_child(pillar)


func _build_preview_pool() -> void:
	if preview_vfx_root == null:
		return
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.52, 0.11, 0.04)
	var base_mat := StandardMaterial3D.new()
	base_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	base_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	base_mat.albedo_color = Color(1.0, 0.90, 0.34, 0.92)

	for _i in range(96):
		var d := MeshInstance3D.new()
		d.mesh = dash_mesh
		d.set_surface_override_material(0, base_mat)
		d.visible = false
		preview_vfx_root.add_child(d)
		_preview_dash_pool.append(d)

	var m_mesh := TorusMesh.new()
	m_mesh.inner_radius = 0.22
	m_mesh.outer_radius = 0.32
	for _i in range(4):
		var bm := MeshInstance3D.new()
		bm.mesh = m_mesh
		bm.rotation.x = PI * 0.5
		bm.set_surface_override_material(0, base_mat)
		bm.visible = false
		preview_vfx_root.add_child(bm)
		_preview_bounce_markers.append(bm)

	_aim_arrow = Node3D.new()
	_aim_arrow.visible = false
	preview_vfx_root.add_child(_aim_arrow)
	_aim_arrow_mat = StandardMaterial3D.new()
	_aim_arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_arrow_mat.albedo_color = Color(1.0, 0.90, 0.28, 0.96)
	var shaft := MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(1.85, 0.18, 0.06)
	shaft.mesh = sbm
	shaft.position = Vector3(1.25, 0.0, 0.44)
	shaft.set_surface_override_material(0, _aim_arrow_mat)
	_aim_arrow.add_child(shaft)
	var tip := MeshInstance3D.new()
	var tcm := CylinderMesh.new()
	tcm.top_radius = 0.0
	tcm.bottom_radius = 0.36
	tcm.height = 0.62
	tip.mesh = tcm
	tip.rotation.z = -PI * 0.5
	tip.position = Vector3(2.38, 0.0, 0.44)
	tip.set_surface_override_material(0, _aim_arrow_mat)
	_aim_arrow.add_child(tip)

	_aim_dmg_label = Label3D.new()
	_aim_dmg_label.position = Vector3(0.0, 1.5, 0.55)
	_aim_dmg_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_aim_dmg_label.no_depth_test = true
	_aim_dmg_label.font_size = 36
	_aim_dmg_label.pixel_size = 0.011
	if _sys_font != null:
		_aim_dmg_label.font = _sys_font
	_aim_dmg_label.visible = false
	preview_vfx_root.add_child(_aim_dmg_label)


func _build_beam_pool() -> void:
	if beam_vfx_root == null:
		return
	var seg_box := BoxMesh.new()
	seg_box.size = Vector3(1.0, 0.44, 0.10)
	for _i in range(BEAM_MAX_BOUNCES + 1):
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = Color(1.0, 0.92, 0.52, 0.92)
		var s := MeshInstance3D.new()
		s.mesh = seg_box
		s.set_surface_override_material(0, smat)
		s.visible = false
		beam_vfx_root.add_child(s)
		_beam_seg_pool.append(s)
		_beam_seg_mats.append(smat)
	var dot_m := SphereMesh.new()
	dot_m.radius = 0.34
	dot_m.height = 0.68
	for _i in range(BEAM_MAX_BOUNCES):
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dmat.albedo_color = Color(1.0, 0.92, 0.52, 0.92)
		var d := MeshInstance3D.new()
		d.mesh = dot_m
		d.set_surface_override_material(0, dmat)
		d.visible = false
		beam_vfx_root.add_child(d)
		_beam_bounce_dots.append(d)
		_beam_dot_mats.append(dmat)

	# 整片扫射扇区预警填充 + 两条边界线
	_beam_sector_imm = ImmediateMesh.new()
	_beam_sector_mat = StandardMaterial3D.new()
	_beam_sector_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_sector_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_sector_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_sector_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_beam_sector_mat.albedo_color = Color(1.0, 0.78, 0.22, 0.24)
	_beam_sector_mesh = MeshInstance3D.new()
	_beam_sector_mesh.mesh = _beam_sector_imm
	_beam_sector_mesh.material_override = _beam_sector_mat
	_beam_sector_mesh.visible = false
	beam_vfx_root.add_child(_beam_sector_mesh)

	_beam_edge_mat = StandardMaterial3D.new()
	_beam_edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_edge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_edge_mat.albedo_color = Color(1.0, 0.90, 0.36, 0.85)
	var edge_box := BoxMesh.new()
	edge_box.size = Vector3(1.0, 0.14, 0.06)
	_beam_edge_start = MeshInstance3D.new()
	_beam_edge_start.mesh = edge_box
	_beam_edge_start.set_surface_override_material(0, _beam_edge_mat)
	_beam_edge_start.visible = false
	beam_vfx_root.add_child(_beam_edge_start)
	_beam_edge_end = MeshInstance3D.new()
	_beam_edge_end.mesh = edge_box
	_beam_edge_end.set_surface_override_material(0, _beam_edge_mat)
	_beam_edge_end.visible = false
	beam_vfx_root.add_child(_beam_edge_end)


func _refresh_aim_preview_visuals() -> void:
	if not aim_freeze_active or player == null:
		_hide_preview_visuals()
		return
	var origin := Vector2(player.global_position.x, player.global_position.y)
	var ratio: float = get_aim_arrow_ratio()
	last_preview_ray = trace_optical_ray(origin, aim_dir, 1, PRISM_BASE_LEN, true)
	var pierced_cnt: int = int(last_preview_ray["crystals_pierced"])
	var col: Color = _color_for_pierce_count(pierced_cnt)

	if _aim_arrow != null:
		_aim_arrow.visible = true
		_aim_arrow.position = Vector3(origin.x, origin.y, 0.35)
		_aim_arrow.rotation = Vector3(0.0, 0.0, atan2(aim_dir.y, aim_dir.x))
		_aim_arrow.scale = Vector3(maxf(0.08, ratio), lerpf(0.72, 1.0, ratio), 1.0)
	if _aim_arrow_mat != null:
		_aim_arrow_mat.albedo_color = Color(1.0, 0.30, 0.16, 0.96).lerp(col, ratio)
	if _aim_dmg_label != null:
		_aim_dmg_label.visible = true
		_aim_dmg_label.position = Vector3(origin.x, origin.y + 1.55, 0.55)
		_aim_dmg_label.text = "穿晶×%d → %d HP" % [pierced_cnt, int(last_preview_ray["projected_damage"])]
		_aim_dmg_label.modulate = col

	var pts: Array = last_preview_ray["points"]
	var used: int = 0
	for s in range(pts.size() - 1):
		var a: Vector2 = pts[s]
		var b: Vector2 = pts[s + 1]
		var seg: Vector2 = b - a
		var seg_len: float = seg.length()
		if seg_len < 0.1:
			continue
		var d_seg: Vector2 = seg / seg_len
		var ang: float = atan2(d_seg.y, d_seg.x)
		var dist: float = 0.7 if s == 0 else 0.35
		while dist < seg_len and used < _preview_dash_pool.size():
			var mp: Vector2 = a + d_seg * dist
			var dash: MeshInstance3D = _preview_dash_pool[used]
			dash.visible = true
			dash.position = Vector3(mp.x, mp.y, 0.34)
			dash.rotation.z = ang
			used += 1
			dist += 0.92
	for k in range(used, _preview_dash_pool.size()):
		_preview_dash_pool[k].visible = false

	var b_pts: Array = last_preview_ray["bounce_points"]
	for i in range(_preview_bounce_markers.size()):
		if i < b_pts.size():
			_preview_bounce_markers[i].visible = true
			_preview_bounce_markers[i].position = Vector3((b_pts[i] as Vector2).x, (b_pts[i] as Vector2).y, 0.34)
		else:
			_preview_bounce_markers[i].visible = false


func _hide_preview_visuals() -> void:
	if _aim_arrow != null:
		_aim_arrow.visible = false
	if _aim_dmg_label != null:
		_aim_dmg_label.visible = false
	for d in _preview_dash_pool:
		d.visible = false
	for bm in _preview_bounce_markers:
		bm.visible = false


func _hide_beam_visuals() -> void:
	for s in _beam_seg_pool:
		s.visible = false
	for d in _beam_bounce_dots:
		d.visible = false
	if _beam_sector_mesh != null:
		_beam_sector_mesh.visible = false
	if _beam_edge_start != null:
		_beam_edge_start.visible = false
	if _beam_edge_end != null:
		_beam_edge_end.visible = false


func _color_for_pierce_count(c_cnt: int) -> Color:
	match clampi(c_cnt, 0, 3):
		0: return Color(1.0, 0.88, 0.30)
		1: return Color(0.42, 0.98, 0.88)
		2: return Color(0.76, 0.96, 1.0)
		_: return Color(1.0, 0.56, 0.94)


func _update_visuals(delta: float) -> void:
	if _backdrop_mat != null:
		var target_col := Color(0.014, 0.016, 0.048) if vacuum_phase else Color(0.024, 0.036, 0.072)
		_backdrop_mat.albedo_color = _backdrop_mat.albedo_color.lerp(target_col, minf(1.0, delta * 3.0))

	for v in valves:
		var ready: bool = valve_cooldown_timer <= 0.0
		(v["status_mat"] as StandardMaterial3D).albedo_color = Color(0.42, 1.0, 0.80) if ready else Color(0.92, 0.58, 0.24)
		(v["label"] as Label3D).text = "手轮阀(X/Y)" if ready else "CD %.0fs" % ceilf(valve_cooldown_timer)
		if ready:
			(v["wheel"] as Node3D).rotation.z += delta * 0.4

	# 让主反击金球上的 CatchRing 持续脉动旋转，在余光中也非常醒目
	if active_incoming_prism_orb != null and is_instance_valid(active_incoming_prism_orb):
		var cr := active_incoming_prism_orb.get_node_or_null("CatchRing") as Node3D
		if cr != null:
			var s: float = lerpf(0.90, 1.24, 0.5 + 0.5 * sin(_anim_time * 9.0))
			cr.scale = Vector3(s, s, 1.0)
			cr.rotation.z += delta * 2.8


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var ratio: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_strength * ratio
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_strength * ratio
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or aim_freeze_active or (player != null and player.has_swallowed_projectile):
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_active = false
	if not aim_freeze_active and (player == null or not player.has_swallowed_projectile):
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(0.92, 0.96, 1.0, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.65, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _spawn_ring_burst(pos: Vector3, color: Color, target_radius: float, dur: float) -> void:
	var ring := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.78
	t.outer_radius = 0.96
	t.rings = 32
	t.ring_segments = 8
	ring.mesh = t
	ring.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.92)
	ring.set_surface_override_material(0, mat)
	add_child(ring)
	ring.position = pos
	ring.scale = Vector3(0.35, 0.35, 1.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(target_radius, target_radius, 1.0), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(ring.queue_free)


## ── 轻量晶振/棱镜音效合成器 ──
func _setup_prism_sfx() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.volume_db = -3.0
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = MIX_RATE
	stream.buffer_length = 0.12
	_sfx_player.stream = stream
	add_child(_sfx_player)
	_sfx_player.play()
	var pb := _sfx_player.get_stream_playback()
	if pb is AudioStreamGeneratorPlayback:
		_sfx_playback = pb as AudioStreamGeneratorPlayback


func _tick_prism_sfx() -> void:
	if _sfx_playback == null:
		return
	var avail: int = _sfx_playback.get_frames_available()
	if avail <= 0:
		return
	var frames := PackedVector2Array()
	frames.resize(avail)
	if _sfx_voices.is_empty():
		for i in range(avail):
			frames[i] = Vector2.ZERO
		_sfx_playback.push_buffer(frames)
		return
	var dt: float = 1.0 / MIX_RATE
	for i in range(avail):
		var s: float = 0.0
		var idx: int = _sfx_voices.size() - 1
		while idx >= 0:
			var v: Dictionary = _sfx_voices[idx]
			var t: float = float(v["t"]) + dt
			var dur: float = float(v["dur"])
			if t >= dur:
				_sfx_voices.remove_at(idx)
				idx -= 1
				continue
			v["t"] = t
			var f: float = lerpf(float(v["f0"]), float(v["f1"]), t / dur)
			var ph: float = float(v["ph"]) + TAU * f * dt
			v["ph"] = ph
			var env: float = minf(1.0, t / 0.002) * exp(-t * float(v["decay"]))
			s += (sin(ph) * 0.72 + sin(ph * 2.41) * 0.28) * env * float(v["amp"])
			idx -= 1
		var c: float = clampf(s, -0.82, 0.82)
		frames[i] = Vector2(c, c)
	_sfx_playback.push_buffer(frames)


func _play_sfx(f0: float, f1: float, dur: float, decay: float, amp: float) -> void:
	if _sfx_voices.size() >= 10:
		_sfx_voices.remove_at(0)
	_sfx_voices.append({
		"f0": f0,
		"f1": f1,
		"t": 0.0,
		"dur": dur,
		"decay": decay,
		"amp": amp * 0.42,
		"ph": 0.0,
	})


## ── HUD 刷新 ──
func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase >= 2:
		vacuum_cycle_enabled = true
		vacuum_phase = false
		atmosphere_timer = AIR_PHASE_DURATION
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	vacuum_cycle_enabled = false
	vacuum_phase = false
	if player != null:
		player.set_in_vacuum(false)
	if boss != null:
		boss.set_in_vacuum(false)
	_clear_all_projectiles()
	_hide_beam_visuals()
	_current_beam_segments.clear()
	_refresh_boss_hud()


func _build_hp_pips() -> void:
	if hp_row == null:
		return
	for child in hp_row.get_children():
		if child is ColorRect:
			child.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 13)
		pip.color = Color(0.42, 0.94, 1.0)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_player_hud() -> void:
	if player == null:
		return
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.92, 0.35, 0.26) if i < player.hp else Color(0.22, 0.25, 0.32, 0.7)
	energy_bar.max_value = maxf(1.0, player.max_normal_energy)
	energy_bar.value = player.normal_energy
	energy_label.text = "%d" % int(roundf(player.normal_energy))
	overcharge_text.text = "爆槽 %.1f / %d" % [player.overcharge_energy / 100.0, player.overcharge_max]
	if aim_freeze_active:
		state_label.text = "状态：1.6s 真时停穿晶瞄准（%.2fs · 松 LB / 按 X 出光！）" % aim_timer
	elif vacuum_phase:
		state_label.text = "状态：0.0g 真空（RB喷气/RT锚柱/砸手轮阀！）"
	else:
		state_label.text = "状态：0.0g 常压星舱 · " + player.get_state_label_text()


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	boss_hp_bar.max_value = boss.max_hp
	boss_hp_bar.value = boss.hp
	boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss.is_defeated:
		boss_phase_label.text = "✓ 星环致礼"
		boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68))
	elif boss.phase == 2:
		boss_phase_label.text = "P2 · 周期真空"
		boss_phase_label.add_theme_color_override("font_color", Color(0.76, 0.80, 1.0))
	else:
		boss_phase_label.text = "P1 · 常压星舱"
		boss_phase_label.add_theme_color_override("font_color", Color(0.52, 0.94, 1.0))
	_refresh_meta_hud()


func _refresh_meta_hud() -> void:
	if atmosphere_label != null:
		if not vacuum_cycle_enabled:
			atmosphere_label.text = "常压 0.0g (水母可用)"
			atmosphere_label.add_theme_color_override("font_color", Color(0.56, 0.96, 1.0))
		elif vacuum_phase:
			atmosphere_label.text = "⚠ 真空 %.1fs (RB/RT)" % maxf(0.0, atmosphere_timer)
			atmosphere_label.add_theme_color_override("font_color", Color(0.92, 0.68, 1.0))
		else:
			atmosphere_label.text = "有气 %.1fs" % maxf(0.0, atmosphere_timer)
			atmosphere_label.add_theme_color_override("font_color", Color(0.52, 1.0, 0.88))
	if valve_label != null:
		if valve_cooldown_timer <= 0.0:
			valve_label.text = "手轮阀 就绪"
			valve_label.add_theme_color_override("font_color", Color(0.62, 1.0, 0.78))
		else:
			valve_label.text = "阀CD %.1fs" % valve_cooldown_timer
			valve_label.add_theme_color_override("font_color", Color(0.96, 0.74, 0.36))
	if crystal_label != null:
		crystal_label.text = "晶核 %d/%d" % [active_crystal_count(), crystals.size()]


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
	var hud_node := get_node_or_null("HUD")
	if hud_node != null:
		_apply_font_recursive(hud_node, _sys_font)
	for n in get_tree().get_nodes_in_group(&"cjk_label3d"):
		if n is Label3D:
			(n as Label3D).font = _sys_font


func _apply_font_recursive(node: Node, font: Font) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", font)
	elif node is Button:
		(node as Button).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
