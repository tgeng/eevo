extends Node3D

## C-06 / W-1 合体版实时扫雷原型总控：「晴空海图沙盘厅」（28.0m × 16.0m · 10×6 竖立 3D 翻砖阵）
## 负责串联：
## - 固定全景稳镜 (0, 7.6, 23.5) fov=42°
## - 10×6 实时扫雷砖阵（首砸必为 0 · 真实 BFS 连锁掀开 · 数字高对比+点数色盲友好 · 3D 翻砖动画）
## - Y 敲钟（0 耗蓝）双重神器：① 插/拔红铜三角旗（友军安全雷）；② 声呐波 + P2 真空铜轨骨传导透亮暗雷 1.2s
## - LB 哑钟静默排雷（误踩未插旗雷 0.45s 滴滴闪烁内按 LB 拆雷吞入钟中，进 D-60 真时停反吐！）
## - B+LB 重钟顶飞冲刺铜蟹狠狠踹进雷阵（首雷 9 HP，相邻连锁 +6 HP/颗 = 9 + 6*n！）
## - 盘面安全格翻完或剩雷 ≤ 3 时自动洗盘布新 12 雷
## - D-72 高位带护栏退门 (-12.8, 13.8)（按 T 脱战） & R 秒重打 & 退出强制恢复 Engine.time_scale = 1.0

const CAM_BASE_POS := Vector3(0.0, 7.6, 23.5)
const CAM_FOV: float = 42.0

const GRID_COLS: int = 10
const GRID_ROWS: int = 6
const MINE_COUNT: int = 12
const RESHUFFLE_MINE_THRESHOLD: int = 3

const TILE_W: float = 2.0
const TILE_H: float = 1.8
const TILE_THICKNESS: float = 0.30
const BOARD_ORIGIN_X: float = -9.0 # 10 列中心：-9, -7, ..., +9（总宽 20.0m）
const BOARD_ORIGIN_Y: float = 1.05 # 6 行中心：1.05, 2.85, ..., 10.05（总高 10.8m）
const BOARD_Z: float = -0.82

const ARM_WARNING_DURATION: float = 0.45
const SONAR_VACUUM_GLOW_DURATION: float = 1.20
const SONAR_AIR_GLOW_DURATION: float = 0.65
const DIG_REACH: float = 2.25
const FLAG_REACH: float = 2.65
const DEFUSE_REACH: float = 3.60

enum TileState { COVERED, REVEALED, FLAGGED, ARMING, DISARMED, DETONATED }

# 高对比度色盲友好数字配色（同时附加圆点点数 ●）
const NUMBER_COLORS: Array[Color] = [
	Color(0.20, 0.55, 0.48), # 0（不显示数字）
	Color(0.10, 0.37, 0.82), # 1 钴蓝
	Color(0.10, 0.54, 0.24), # 2 翠绿
	Color(0.84, 0.16, 0.16), # 3 朱红
	Color(0.35, 0.16, 0.61), # 4 深紫
	Color(0.61, 0.24, 0.05), # 5 赭褐
	Color(0.05, 0.49, 0.53), # 6 孔雀青
	Color(0.11, 0.13, 0.16), # 7 墨炭
	Color(0.29, 0.31, 0.41), # 8 烟灰紫
]

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossMinesweeper = $BossMinesweeper
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var board_root: Node3D = $BoardRoot
@onready var escape_door_trigger: Area3D = $Triggers/EscapeDoorTrigger
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var compass_bg: Node3D = $Backdrop/CompassRose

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
@onready var board_meta_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BoardMetaLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 扫雷核心状态
var tiles: Array[Dictionary] = []
var mines_placed: bool = false
var vacuum_active: bool = false
var reshuffle_count: int = 0
var last_bfs_flipped: int = 0
var last_chain_count: int = 0
var last_chain_damage: int = 0
var _mines_defused_total: int = 0
var _mines_detonated_total: int = 0

# 运行态计时器与视觉缓存
var _rail_mats: Array[StandardMaterial3D] = []
var _hover_frame: Node3D = null
var _hover_cell: Vector2i = Vector2i(-1, -1)
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.15
var _hitstop_active: bool = false
var _hp_pips: Array[ColorRect] = []
var _popup_font: SystemFont = null
var _attack_was_down: bool = false
var _iron_was_down: bool = false
var _tuck_was_down: bool = false
var _in_escape_alcove: bool = false
var _env_mat_day_bg := Color(0.62, 0.81, 0.90)
var _env_mat_vac_bg := Color(0.14, 0.25, 0.36)
var _env_day_amb := Color(0.84, 0.90, 0.94)
var _env_vac_amb := Color(0.26, 0.48, 0.62)
var _rail_pulse_timer: float = 0.0
var _rail_pulse_cell: Vector2i = Vector2i(-1, -1)
var _quit_confirm_timer: float = 0.0


func _ready() -> void:
	_apply_cjk_system_font()
	_build_hp_pips()

	if camera != null:
		camera.position = CAM_BASE_POS
		camera.fov = CAM_FOV
		camera.current = true

	if player != null:
		player.audio_chime = audio_chime
		player.respawn_position = Vector3(-7.5, 0.85, 0.0)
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
				_in_escape_alcove = true
				_show_toast("高位退门 · 按 T 脱战返回（保留通关记录）", Color(0.56, 0.96, 1.0))
		)
		escape_door_trigger.body_exited.connect(func(b: Node3D) -> void:
			if b.is_in_group(&"player"):
				_in_escape_alcove = false
		)

	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)

	_build_board_visuals()
	reset_board(-1, false)
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("晴空海图沙盘厅 · X/B 掀砖首砸必开大片！Y 插旗/声呐 · LB 哑钟拆雷 · B+LB 踹蟹进雷阵！", Color(0.98, 0.88, 0.42))


func _exit_tree() -> void:
	# 强制恢复全局时间流速，防 D-60 时停期间退场景锁死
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
	elif ke.physical_keycode == KEY_T:
		escape_reset()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if player != null and is_instance_valid(player):
		# D-60 真时停冻结期间不推进雷倒计时与 Boss 碰撞
		if not player.has_swallowed_projectile:
			_handle_player_board_inputs()
			_tick_tiles(delta)
			_check_boss_mine_collisions()
			_check_reflected_projectile_mine_hits()
			_update_hover_frame()


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_atmosphere(delta)
	if compass_bg != null:
		compass_bg.rotation.z += delta * (0.14 if vacuum_active else 0.05)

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


## 检测玩家针对海图砖阵的实时操作（不修改 eevo_player.gd！）
func _handle_player_board_inputs() -> void:
	var atk_down: bool = Input.is_action_pressed(&"attack")
	var atk_just: bool = atk_down and not _attack_was_down
	_attack_was_down = atk_down

	var iron_down: bool = Input.is_action_pressed(&"iron_ball")
	var iron_just: bool = iron_down and not _iron_was_down
	_iron_was_down = iron_down

	var tuck_down: bool = Input.is_action_pressed(&"bell_tuck")
	var tuck_just: bool = tuck_down and not _tuck_was_down
	_tuck_was_down = tuck_down

	# 1. LB 哑钟优先静音拆掉正在滴滴闪烁（0.45s）的未插旗暗雷！
	if tuck_just:
		try_defuse_mine_with_mute_bell(player.global_position)

	# 2. X/J 或单独按 B（避免抢 B+LB 重钟组合键！）→ 掀开身旁未翻海图砖
	if atk_just or (iron_just and not tuck_down):
		var target: Vector2i = find_nearest_tile_in_states(player.global_position, [TileState.COVERED], DIG_REACH)
		if target.x >= 0:
			dig_tile(target.x, target.y, true)


## ------------------------------------------------------------
## 扫雷棋盘坐标与数据结构
## ------------------------------------------------------------

func is_valid_cell(cx: int, cy: int) -> bool:
	return cx >= 0 and cx < GRID_COLS and cy >= 0 and cy < GRID_ROWS


func _cell_idx(cx: int, cy: int) -> int:
	return cy * GRID_COLS + cx


func grid_to_world(cx: int, cy: int) -> Vector3:
	return Vector3(BOARD_ORIGIN_X + float(cx) * TILE_W, BOARD_ORIGIN_Y + float(cy) * TILE_H, BOARD_Z)


func world_to_grid(pos: Vector3) -> Vector2i:
	var cx: int = int(roundf((pos.x - BOARD_ORIGIN_X) / TILE_W))
	var cy: int = int(roundf((pos.y - BOARD_ORIGIN_Y) / TILE_H))
	if not is_valid_cell(cx, cy):
		return Vector2i(-1, -1)
	return Vector2i(cx, cy)


func get_tile_data(cx: int, cy: int) -> Dictionary:
	if not is_valid_cell(cx, cy):
		return {}
	return tiles[_cell_idx(cx, cy)]


func find_nearest_tile_in_states(world_pos: Vector3, allowed_states: Array, max_dist: float) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d2: float = max_dist * max_dist
	for cy in range(GRID_ROWS):
		for cx in range(GRID_COLS):
			var t: Dictionary = tiles[_cell_idx(cx, cy)]
			if not allowed_states.has(int(t["state"])):
				continue
			var wp: Vector3 = grid_to_world(cx, cy)
			var dx: float = wp.x - world_pos.x
			var dy: float = wp.y - world_pos.y
			var d2: float = dx * dx + dy * dy
			if d2 <= best_d2:
				best_d2 = d2
				best = Vector2i(cx, cy)
	return best


## 重置海图盘面（is_reshuffle=true 时计入洗盘次数并播庆典金铃）
func reset_board(_seed_override: int = -1, is_reshuffle: bool = false) -> void:
	mines_placed = false
	if is_reshuffle:
		reshuffle_count += 1
		if audio_chime != null:
			audio_chime.play_jackpot_chime()
		_show_toast("海图重洗（第 %d 盘）！新一批 12 颗水雷已埋好，首砸必安全！" % reshuffle_count, Color(1.0, 0.88, 0.34))

	for i in range(tiles.size()):
		var t: Dictionary = tiles[i]
		t["has_mine"] = false
		t["adj_mines"] = 0
		t["state"] = TileState.COVERED
		t["arm_timer"] = 0.0
		t["sonar_timer"] = 0.0
		tiles[i] = t
		_sync_tile_visual(i, false)
	_refresh_boss_hud()


## 100% 保证首砸安全：在排除 (first_cx, first_cy) 及全部 8 邻格后随机埋入 12 颗水雷
func place_mines_safe(first_cx: int, first_cy: int, seed_override: int = -1) -> void:
	for i in range(tiles.size()):
		tiles[i]["has_mine"] = false

	var candidates: Array[int] = []
	for cy in range(GRID_ROWS):
		for cx in range(GRID_COLS):
			if abs(cx - first_cx) <= 1 and abs(cy - first_cy) <= 1:
				continue
			candidates.append(_cell_idx(cx, cy))

	var rng := RandomNumberGenerator.new()
	if seed_override >= 0:
		rng.seed = seed_override
	else:
		rng.randomize()

	# Fisher-Yates 洗牌取前 MINE_COUNT 个（必不重复）
	for i in range(candidates.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp

	var to_place: int = mini(MINE_COUNT, candidates.size())
	for k in range(to_place):
		tiles[candidates[k]]["has_mine"] = true

	recompute_all_adj_counts()
	mines_placed = true
	_refresh_boss_hud()


## 精确重算全盘 60 格的 8 邻格水雷数（0~8）
func recompute_all_adj_counts() -> void:
	for cy in range(GRID_ROWS):
		for cx in range(GRID_COLS):
			var count: int = 0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nx: int = cx + dx
					var ny: int = cy + dy
					if is_valid_cell(nx, ny) and bool(tiles[_cell_idx(nx, ny)]["has_mine"]):
						count += 1
			tiles[_cell_idx(cx, cy)]["adj_mines"] = count


## ------------------------------------------------------------
## 核心扫雷动作：掀砖 BFS / Y 插旗与声呐 / LB 哑钟拆雷 / 连锁爆破
## ------------------------------------------------------------

## 掀开海图方砖（首砸自动安全布雷；翻出 0 自动 BFS 哗啦啦连掀大片并小伤 Boss 充能！）
func dig_tile(cx: int, cy: int, _from_player_input: bool = true) -> Dictionary:
	var result := {"action": "none", "flipped": 0, "bonus_damage": 0}
	if not is_valid_cell(cx, cy):
		return result

	var idx: int = _cell_idx(cx, cy)
	var t: Dictionary = tiles[idx]
	var st: int = int(t["state"])

	# 红旗锁定的“友军安全雷”——玩家绝不会误踩引爆！
	if st == TileState.FLAGGED:
		_show_toast("红旗锁定中！留给测绘铜蟹去踩（再按 Y 可拔旗）", Color(1.0, 0.72, 0.36))
		result["action"] = "blocked_by_flag"
		return result
	if st != TileState.COVERED:
		return result

	if not mines_placed:
		place_mines_safe(cx, cy)
		t = tiles[idx]

	# 误踩未插旗水雷 → 进入 0.45s 滴滴警告窗口，玩家可按 LB 哑钟静默拆雷！
	if bool(t["has_mine"]):
		trigger_mine_arming(cx, cy)
		result["action"] = "arming"
		return result

	# 真实 BFS 展开（用游标 head 实现 O(1) 出队）
	var queue: Array[Vector2i] = [Vector2i(cx, cy)]
	var head: int = 0
	var flipped_list: Array[Vector2i] = []

	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var cidx: int = _cell_idx(cur.x, cur.y)
		var ct: Dictionary = tiles[cidx]
		if int(ct["state"]) != TileState.COVERED or bool(ct["has_mine"]):
			continue
		ct["state"] = TileState.REVEALED
		ct["sonar_timer"] = 0.0
		tiles[cidx] = ct
		flipped_list.append(cur)

		var dist: int = abs(cur.x - cx) + abs(cur.y - cy)
		_sync_tile_visual(cidx, true, minf(0.42, float(dist) * 0.032))

		if int(ct["adj_mines"]) == 0:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nx: int = cur.x + dx
					var ny: int = cur.y + dy
					if is_valid_cell(nx, ny):
						var nt: Dictionary = tiles[_cell_idx(nx, ny)]
						if int(nt["state"]) == TileState.COVERED and not bool(nt["has_mine"]):
							queue.append(Vector2i(nx, ny))

	var flipped_count: int = flipped_list.size()
	last_bfs_flipped = flipped_count
	result["action"] = "revealed"
	result["flipped"] = flipped_count

	# 清脆五声音阶海图掀砖声
	if audio_chime != null:
		var steps: int = mini(flipped_count, 5)
		for s in range(steps):
			audio_chime.play_bumper_pentatonic(s)

	# 每次 BFS 连掀（>= 2 格）顺带冲击测绘铜蟹小伤 + 充能！
	if flipped_count >= 2:
		var bonus_dmg: int = 4 if flipped_count >= 12 else (3 if flipped_count >= 6 else 2)
		result["bonus_damage"] = bonus_dmg
		if boss != null and is_instance_valid(boss) and not boss.is_defeated:
			var dealt: int = boss.apply_damage_with_phase_lock(bonus_dmg, &"bfs_wave")
			if dealt > 0:
				_spawn_board_popup("海图连掀 %d 格！-%d HP" % [flipped_count, dealt], grid_to_world(cx, cy), Color(0.42, 0.96, 0.88))
		if player != null and is_instance_valid(player):
			player._refill_normal_energy(minf(player.max_normal_energy, 12.0 + float(flipped_count) * 1.5))
			player.overcharge_energy = minf(float(player.overcharge_max) * 100.0, player.overcharge_energy + 18.0)
			player.stats_changed.emit()
		_on_camera_shake(0.14, 0.12)
		_show_toast("BFS 哗啦连掀 %d 格！冲击铜蟹 %d 伤并充能！" % [flipped_count, bonus_dmg], Color(0.46, 0.96, 0.88))

	_check_auto_reshuffle()
	_refresh_boss_hud()
	return result


## 让未插旗水雷进入 0.45s 滴滴闪烁倒计时（LB 可当场静音拆雷！）
func trigger_mine_arming(cx: int, cy: int) -> bool:
	if not is_valid_cell(cx, cy):
		return false
	var idx: int = _cell_idx(cx, cy)
	var t: Dictionary = tiles[idx]
	if not bool(t["has_mine"]) or int(t["state"]) != TileState.COVERED:
		return false
	t["state"] = TileState.ARMING
	t["arm_timer"] = ARM_WARNING_DURATION
	tiles[idx] = t
	_sync_tile_visual(idx, false)
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()
	_spawn_board_popup("滴! 快按 LB 拆雷!", grid_to_world(cx, cy), Color(1.0, 0.42, 0.24))
	_show_toast("踩到暗雷！0.45s 内快按 LB 哑钟静音拆雷（进 D-60 时停反炸）！", Color(1.0, 0.48, 0.24))
	return true


## Y 敲钟（0 耗蓝）双重神器：① 插/拔红铜三角旗；② 发射柔和青金声呐波（P2 真空骨传导透亮 1.2s！）
func on_player_chime_y() -> void:
	if player == null or not is_instance_valid(player):
		return
	var target: Vector2i = find_nearest_tile_in_states(player.global_position, [TileState.COVERED, TileState.FLAGGED], FLAG_REACH)
	if target.x >= 0:
		toggle_flag_tile(target.x, target.y)
	emit_sonar_wave(player.global_position)


## 插/拔红铜三角旗（锁住友军安全雷，自己踩不爆，留给 Boss 炸！）
func toggle_flag_tile(cx: int, cy: int) -> bool:
	if not is_valid_cell(cx, cy):
		return false
	var idx: int = _cell_idx(cx, cy)
	var t: Dictionary = tiles[idx]
	var st: int = int(t["state"])
	if st == TileState.COVERED:
		t["state"] = TileState.FLAGGED
		tiles[idx] = t
		_sync_tile_visual(idx, false)
		if audio_chime != null:
			audio_chime.play_iron_clang()
		_spawn_board_popup("插旗!", grid_to_world(cx, cy), Color(1.0, 0.34, 0.24))
		_show_toast("插下红铜三角旗！安全锁定，快 B+LB 踹铜蟹进来！", Color(1.0, 0.46, 0.32))
		_refresh_boss_hud()
		return true
	elif st == TileState.FLAGGED:
		t["state"] = TileState.COVERED
		tiles[idx] = t
		_sync_tile_visual(idx, false)
		_show_toast("已拔除红旗", Color(0.86, 0.90, 0.94))
		_refresh_boss_hud()
		return true
	return false


## 发射青金声呐波：在 P2 真空海雾下沿铜轨骨传导透亮周围 1 格暗雷 1.2s（P1 也给 0.65s 柔光反馈）
func emit_sonar_wave(center_world: Vector3) -> int:
	_spawn_sonar_ring_vfx(center_world)
	var glow_dur: float = SONAR_VACUUM_GLOW_DURATION if vacuum_active else SONAR_AIR_GLOW_DURATION
	var nearest := Vector2i(
		clampi(int(roundf((center_world.x - BOARD_ORIGIN_X) / TILE_W)), 0, GRID_COLS - 1),
		clampi(int(roundf((center_world.y - BOARD_ORIGIN_Y) / TILE_H)), 0, GRID_ROWS - 1)
	)
	_rail_pulse_cell = nearest
	_rail_pulse_timer = glow_dur

	var lit_count: int = 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx: int = nearest.x + dx
			var ny: int = nearest.y + dy
			if not is_valid_cell(nx, ny):
				continue
			var idx: int = _cell_idx(nx, ny)
			var t: Dictionary = tiles[idx]
			if bool(t["has_mine"]) and (int(t["state"]) == TileState.COVERED or int(t["state"]) == TileState.FLAGGED):
				t["sonar_timer"] = glow_dur
				tiles[idx] = t
				_sync_tile_visual(idx, false)
				lit_count += 1
	if vacuum_active and lit_count > 0:
		_show_toast("铜轨骨传导！声呐透亮周围 %d 颗暗雷（%.1fs）" % [lit_count, glow_dur], Color(0.42, 0.96, 1.0))
	return lit_count


## LB 哑钟静默排雷：在 0.45s 滴滴警告窗内静音拆雷并吞入钟里，进 D-60 真时停反吐！
func try_defuse_mine_with_mute_bell(world_pos: Vector3) -> bool:
	var target: Vector2i = find_nearest_tile_in_states(world_pos, [TileState.ARMING], DEFUSE_REACH)
	if target.x < 0:
		return false
	var idx: int = _cell_idx(target.x, target.y)
	var t: Dictionary = tiles[idx]
	t["state"] = TileState.DISARMED
	t["arm_timer"] = 0.0
	t["sonar_timer"] = 0.0
	tiles[idx] = t
	_mines_defused_total += 1
	_sync_tile_visual(idx, false)

	if audio_chime != null:
		audio_chime.play_parry_ding()

	if player != null and is_instance_valid(player):
		player._consume_parry_success()
		player._refill_normal_energy(player.max_normal_energy)
		player.gain_overcharge(1)
		player._begin_projectile_swallow()

	_spawn_board_popup("哑钟拆雷!", grid_to_world(target.x, target.y), Color(0.46, 0.98, 0.92))
	_show_toast("哑钟静音拆雷成功！已吞入钟内进 D-60 时停反吐炸飞 Boss！", Color(0.46, 0.98, 0.92))
	_check_auto_reshuffle()
	_refresh_boss_hud()
	return true


## 引爆雷阵连锁：首颗 9 HP，8 邻格连锁每多 1 颗 +6 HP（total = 9 + 6 * n）！
func trigger_mine_chain(start_cx: int, start_cy: int, source: StringName = &"b_lb_kick") -> int:
	if not is_valid_cell(start_cx, start_cy):
		return 0
	var start_idx: int = _cell_idx(start_cx, start_cy)
	var st_tile: Dictionary = tiles[start_idx]
	if not bool(st_tile["has_mine"]):
		return 0
	var st_state: int = int(st_tile["state"])
	if st_state != TileState.COVERED and st_state != TileState.FLAGGED and st_state != TileState.ARMING:
		return 0

	# BFS 收集 8 邻格内所有相连未引爆水雷
	var queue: Array[Vector2i] = [Vector2i(start_cx, start_cy)]
	var visited: Dictionary = {start_idx: true}
	var chain_cells: Array[Vector2i] = []
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		chain_cells.append(cur)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var nx: int = cur.x + dx
				var ny: int = cur.y + dy
				if not is_valid_cell(nx, ny):
					continue
				var nidx: int = _cell_idx(nx, ny)
				if visited.has(nidx):
					continue
				var nt: Dictionary = tiles[nidx]
				var ns: int = int(nt["state"])
				if bool(nt["has_mine"]) and (ns == TileState.COVERED or ns == TileState.FLAGGED or ns == TileState.ARMING):
					visited[nidx] = true
					queue.append(Vector2i(nx, ny))

	var count: int = chain_cells.size()
	var extra: int = maxi(0, count - 1)
	var total_dmg: int = 9 + 6 * extra
	last_chain_count = count
	last_chain_damage = total_dmg

	for i in range(chain_cells.size()):
		var c: Vector2i = chain_cells[i]
		var cidx: int = _cell_idx(c.x, c.y)
		tiles[cidx]["state"] = TileState.DETONATED
		tiles[cidx]["arm_timer"] = 0.0
		tiles[cidx]["sonar_timer"] = 0.0
		_mines_detonated_total += 1
		_sync_tile_visual(cidx, false)
		_spawn_mine_explosion_vfx(grid_to_world(c.x, c.y), float(i) * 0.07)

	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()

	var blast_pos: Vector3 = grid_to_world(start_cx, start_cy)
	if boss != null and is_instance_valid(boss) and not boss.is_defeated:
		var dealt: int = boss.apply_damage_with_phase_lock(total_dmg, source)
		boss.on_mine_chain_blast(count, dealt, blast_pos)
		_show_toast("雷阵连爆 ×%d 颗！造成 %d HP（9 + 6×%d）巨额伤害！" % [count, total_dmg, extra], Color(1.0, 0.48, 0.18))
	_check_auto_reshuffle()
	_refresh_boss_hud()
	return total_dmg


func get_remaining_active_mines() -> int:
	var c: int = 0
	for t in tiles:
		var st: int = int(t["state"])
		if bool(t["has_mine"]) and (st == TileState.COVERED or st == TileState.FLAGGED or st == TileState.ARMING):
			c += 1
	return c


func get_remaining_safe_unrevealed() -> int:
	var c: int = 0
	for t in tiles:
		if not bool(t["has_mine"]) and (int(t["state"]) == TileState.COVERED or int(t["state"]) == TileState.FLAGGED):
			c += 1
	return c


func get_flagged_count() -> int:
	var c: int = 0
	for t in tiles:
		if int(t["state"]) == TileState.FLAGGED:
			c += 1
	return c


## 辅助 B+LB 重钟踹飞方向：若玩家没有强行反向操舵，温和牵引到最近的红旗雷/活跃雷簇
func get_preferred_mine_kick_dir(boss_pos: Vector3, player_aim: Vector3) -> Vector3:
	var best_pos := Vector3.ZERO
	var best_score: float = INF
	var found_flagged: bool = false
	for cy in range(GRID_ROWS):
		for cx in range(GRID_COLS):
			var t: Dictionary = tiles[_cell_idx(cx, cy)]
			var st: int = int(t["state"])
			if not bool(t["has_mine"]) or (st != TileState.FLAGGED and st != TileState.COVERED):
				continue
			var is_flag: bool = (st == TileState.FLAGGED)
			if found_flagged and not is_flag:
				continue
			var wp: Vector3 = grid_to_world(cx, cy)
			var dist: float = Vector2(wp.x - boss_pos.x, wp.y - boss_pos.y).length()
			if is_flag and not found_flagged:
				found_flagged = true
				best_score = dist
				best_pos = wp
			elif dist < best_score:
				best_score = dist
				best_pos = wp
	if best_score < INF:
		var to_mine := Vector3(best_pos.x - boss_pos.x, best_pos.y - boss_pos.y, 0.0)
		if to_mine.length_squared() > 0.25:
			var aim_n: Vector3 = player_aim.normalized()
			return (aim_n * 0.35 + to_mine.normalized() * 0.65).normalized()
	return player_aim.normalized()


func _check_auto_reshuffle() -> void:
	if not mines_placed:
		return
	if get_remaining_safe_unrevealed() <= 0 or get_remaining_active_mines() <= RESHUFFLE_MINE_THRESHOLD:
		reset_board(-1, true)


func _tick_tiles(delta: float) -> void:
	for i in range(tiles.size()):
		var t: Dictionary = tiles[i]
		var changed: bool = false
		if int(t["state"]) == TileState.ARMING:
			t["arm_timer"] = maxf(0.0, float(t["arm_timer"]) - delta)
			var bulb: MeshInstance3D = t["mine_bulb"] as MeshInstance3D
			if bulb != null:
				var pulse: float = 1.0 + 0.24 * sin(float(t["arm_timer"]) * 45.0)
				bulb.scale = Vector3(pulse, pulse, pulse)
			if float(t["arm_timer"]) <= 0.0:
				# 0.45s 内未按 LB 拆雷 → 单颗轻惩扣 1 HP 并弹开（D-06 不重置已掀数字）
				t["state"] = TileState.DETONATED
				_mines_detonated_total += 1
				changed = true
				var wp: Vector3 = grid_to_world(i % GRID_COLS, i / GRID_COLS)
				_spawn_mine_explosion_vfx(wp, 0.0)
				if audio_chime != null:
					audio_chime.play_hit()
				if player != null and is_instance_valid(player):
					var away := Vector3(signf(player.global_position.x - wp.x), 0.55, 0.0)
					if absf(away.x) < 0.1:
						away.x = -1.0
					player.take_damage(1, away, &"mine_timeout")
				_check_auto_reshuffle()
		if float(t["sonar_timer"]) > 0.0:
			t["sonar_timer"] = maxf(0.0, float(t["sonar_timer"]) - delta)
			var sr: MeshInstance3D = t["sonar_ring"] as MeshInstance3D
			if sr != null:
				sr.visible = float(t["sonar_timer"]) > 0.0
				if sr.visible:
					var s_alpha: float = clampf(float(t["sonar_timer"]) / (SONAR_VACUUM_GLOW_DURATION if vacuum_active else SONAR_AIR_GLOW_DURATION), 0.0, 1.0)
					var smat := sr.get_surface_override_material(0) as StandardMaterial3D
					if smat != null:
						smat.albedo_color.a = s_alpha * (0.92 if vacuum_active else 0.55)
		if changed:
			tiles[i] = t
			_sync_tile_visual(i, false)
		else:
			tiles[i] = t


## 检查 Boss 与雷阵碰撞：B+LB 踹飞态可撞爆任何活跃雷；常态只触发玩家 Y 插旗锁定的友军陷阱雷（严格 D-68！）
func _check_boss_mine_collisions() -> void:
	if boss == null or not is_instance_valid(boss) or boss.is_defeated or not mines_placed:
		return
	var b_center: Vector3 = boss.get_hit_center()
	var is_kicked: bool = boss.player_launched

	for cy in range(GRID_ROWS):
		for cx in range(GRID_COLS):
			var idx: int = _cell_idx(cx, cy)
			var t: Dictionary = tiles[idx]
			if not bool(t["has_mine"]):
				continue
			var st: int = int(t["state"])
			var can_trigger: bool = false
			var src: StringName = &"b_lb_kick"
			if is_kicked and (st == TileState.COVERED or st == TileState.FLAGGED or st == TileState.ARMING):
				can_trigger = true
				src = &"b_lb_kick"
			elif (not is_kicked) and st == TileState.FLAGGED:
				# 玩家主动插旗的友军安全雷，Boss 压过来也会炸！
				can_trigger = true
				src = &"flagged_mine"
			if not can_trigger:
				continue

			var wp: Vector3 = grid_to_world(cx, cy)
			if absf(b_center.x - wp.x) <= 1.48 and absf(b_center.y - wp.y) <= 1.32:
				trigger_mine_chain(cx, cy, src)
				return


## 检查玩家 D-60 吞弹反吐光弹穿过活跃水雷时直接引爆连锁！
func _check_reflected_projectile_mine_hits() -> void:
	if not mines_placed:
		return
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		var proj := node as EnemyProjectile
		if proj == null or not is_instance_valid(proj) or not proj.is_player_reflected:
			continue
		var ppos: Vector3 = proj.global_position
		var g := world_to_grid(ppos)
		if g.x < 0:
			continue
		var t: Dictionary = tiles[_cell_idx(g.x, g.y)]
		var st: int = int(t["state"])
		if bool(t["has_mine"]) and (st == TileState.COVERED or st == TileState.FLAGGED or st == TileState.ARMING):
			trigger_mine_chain(g.x, g.y, &"swallow_mine_chain")
			proj.queue_free()


## ------------------------------------------------------------
## 3D 海图砖阵搭建与动画视觉
## ------------------------------------------------------------

func _build_board_visuals() -> void:
	if board_root == null:
		return
	for child in board_root.get_children():
		child.queue_free()
	tiles.clear()
	_rail_mats.clear()

	# 1. 外框拉丝黄铜边框
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.78, 0.60, 0.28)
	frame_mat.metallic = 0.72
	frame_mat.roughness = 0.30

	var total_w: float = float(GRID_COLS) * TILE_W
	var total_h: float = float(GRID_ROWS) * TILE_H
	var mid_y: float = BOARD_ORIGIN_Y + (float(GRID_ROWS - 1) * TILE_H) * 0.5
	var rim_specs: Array[Dictionary] = [
		{"pos": Vector3(0.0, mid_y + total_h * 0.5 + 0.16, BOARD_Z - 0.04), "size": Vector3(total_w + 0.64, 0.30, 0.44)},
		{"pos": Vector3(0.0, mid_y - total_h * 0.5 - 0.16, BOARD_Z - 0.04), "size": Vector3(total_w + 0.64, 0.30, 0.44)},
		{"pos": Vector3(-total_w * 0.5 - 0.16, mid_y, BOARD_Z - 0.04), "size": Vector3(0.30, total_h + 0.30, 0.44)},
		{"pos": Vector3(total_w * 0.5 + 0.16, mid_y, BOARD_Z - 0.04), "size": Vector3(0.30, total_h + 0.30, 0.44)},
	]
	for spec in rim_specs:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec["size"]
		bar.mesh = bm
		bar.position = spec["pos"]
		bar.set_surface_override_material(0, frame_mat)
		board_root.add_child(bar)

	# 2. P2 骨传导铜轨（纵横细轨，在真空海雾下骤亮！）
	for cx in range(GRID_COLS):
		var vmat := _create_rail_mat()
		var vbar := MeshInstance3D.new()
		var vm := BoxMesh.new()
		vm.size = Vector3(0.08, total_h, 0.12)
		vbar.mesh = vm
		vbar.position = Vector3(BOARD_ORIGIN_X + float(cx) * TILE_W, mid_y, BOARD_Z - 0.18)
		vbar.set_surface_override_material(0, vmat)
		board_root.add_child(vbar)
		_rail_mats.append(vmat)
	for cy in range(GRID_ROWS):
		var hmat := _create_rail_mat()
		var hbar := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(total_w, 0.08, 0.12)
		hbar.mesh = hm
		hbar.position = Vector3(0.0, BOARD_ORIGIN_Y + float(cy) * TILE_H, BOARD_Z - 0.18)
		hbar.set_surface_override_material(0, hmat)
		board_root.add_child(hbar)
		_rail_mats.append(hmat)

	# 3. 创建 60 块独立可 3D 翻面的海图方砖
	var tile_box := BoxMesh.new()
	tile_box.size = Vector3(TILE_W - 0.14, TILE_H - 0.14, TILE_THICKNESS)

	var bevel_box := BoxMesh.new()
	bevel_box.size = Vector3(TILE_W - 0.34, TILE_H - 0.34, 0.04)

	var flag_pole_mesh := CylinderMesh.new()
	flag_pole_mesh.top_radius = 0.04
	flag_pole_mesh.bottom_radius = 0.04
	flag_pole_mesh.height = 1.05

	var flag_cloth_mesh := PrismMesh.new()
	flag_cloth_mesh.size = Vector3(0.68, 0.62, 0.09)

	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.42
	bulb_mesh.height = 0.84

	var sonar_torus := TorusMesh.new()
	sonar_torus.inner_radius = 0.50
	sonar_torus.outer_radius = 0.66

	var cover_bevel_mat := StandardMaterial3D.new()
	cover_bevel_mat.albedo_color = Color(0.84, 0.72, 0.48)
	cover_bevel_mat.roughness = 0.55

	var flag_red_mat := StandardMaterial3D.new()
	flag_red_mat.albedo_color = Color(0.90, 0.20, 0.14)
	flag_red_mat.emission_enabled = true
	flag_red_mat.emission = Color(0.94, 0.28, 0.16)
	flag_red_mat.emission_energy_multiplier = 0.55

	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.88, 0.72, 0.30)
	pole_mat.metallic = 0.8

	for cy in range(GRID_ROWS):
		for cx in range(GRID_COLS):
			var pivot := Node3D.new()
			pivot.name = "Tile_%d_%d" % [cx, cy]
			pivot.position = grid_to_world(cx, cy)
			board_root.add_child(pivot)

			# 砖体主体（绕 Y 旋转 0 -> PI 实现 3D 翻砖）
			var flip_body := Node3D.new()
			flip_body.name = "FlipBody"
			pivot.add_child(flip_body)

			var slab := MeshInstance3D.new()
			slab.mesh = tile_box
			var slab_mat := StandardMaterial3D.new()
			slab_mat.albedo_color = Color(0.89, 0.85, 0.75) if ((cx + cy) % 2 == 0) else Color(0.82, 0.78, 0.68)
			slab_mat.roughness = 0.58
			slab.set_surface_override_material(0, slab_mat)
			flip_body.add_child(slab)

			# 正面装饰凹框（未翻状态）
			var bevel := MeshInstance3D.new()
			bevel.mesh = bevel_box
			bevel.position = Vector3(0.0, 0.0, TILE_THICKNESS * 0.5 + 0.01)
			bevel.set_surface_override_material(0, cover_bevel_mat)
			flip_body.add_child(bevel)

			# 背面数字与点数（朝 -Z，翻砖 180° 后正好面向摄像机 +Z！）
			var back_face := Node3D.new()
			back_face.position = Vector3(0.0, 0.0, -TILE_THICKNESS * 0.5 - 0.03)
			back_face.rotation.y = PI
			flip_body.add_child(back_face)

			var num_lbl := Label3D.new()
			num_lbl.text = ""
			num_lbl.font_size = 96
			num_lbl.pixel_size = 0.011
			num_lbl.outline_size = 12
			num_lbl.outline_modulate = Color(0.06, 0.08, 0.12, 0.96)
			num_lbl.position = Vector3(0.0, 0.10, 0.0)
			if _popup_font != null:
				num_lbl.font = _popup_font
			back_face.add_child(num_lbl)

			var pip_lbl := Label3D.new()
			pip_lbl.text = ""
			pip_lbl.font_size = 34
			pip_lbl.pixel_size = 0.0085
			pip_lbl.outline_size = 6
			pip_lbl.outline_modulate = Color(0.05, 0.07, 0.10, 0.95)
			pip_lbl.position = Vector3(0.0, -0.52, 0.0)
			if _popup_font != null:
				pip_lbl.font = _popup_font
			back_face.add_child(pip_lbl)

			# 红铜三角旗（不随 FlipBody 旋转，插在覆盖砖正面）
			var flag_node := Node3D.new()
			flag_node.position = Vector3(0.0, 0.0, TILE_THICKNESS * 0.5 + 0.18)
			flag_node.visible = false
			var pole := MeshInstance3D.new()
			pole.mesh = flag_pole_mesh
			pole.position = Vector3(-0.24, 0.0, 0.0)
			pole.set_surface_override_material(0, pole_mat)
			flag_node.add_child(pole)
			var cloth := MeshInstance3D.new()
			cloth.mesh = flag_cloth_mesh
			cloth.rotation.z = deg_to_rad(-90.0)
			cloth.position = Vector3(0.10, 0.22, 0.0)
			cloth.set_surface_override_material(0, flag_red_mat)
			flag_node.add_child(cloth)
			pivot.add_child(flag_node)

			# 触发倒计时闪烁的 3D 海雷球
			var bulb := MeshInstance3D.new()
			bulb.mesh = bulb_mesh
			bulb.position = Vector3(0.0, 0.0, TILE_THICKNESS * 0.5 + 0.36)
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = Color(0.96, 0.22, 0.14)
			bmat.emission_enabled = true
			bmat.emission = Color(1.0, 0.32, 0.10)
			bmat.emission_energy_multiplier = 3.0
			bulb.set_surface_override_material(0, bmat)
			bulb.visible = false
			pivot.add_child(bulb)

			# Y 声呐骨传导透亮环
			var sring := MeshInstance3D.new()
			sring.mesh = sonar_torus
			sring.rotation.x = deg_to_rad(90.0)
			sring.position = Vector3(0.0, 0.0, TILE_THICKNESS * 0.5 + 0.14)
			var smat := StandardMaterial3D.new()
			smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			smat.albedo_color = Color(0.32, 0.96, 1.0, 0.88)
			smat.emission_enabled = true
			smat.emission = Color(0.42, 0.94, 1.0)
			smat.emission_energy_multiplier = 3.2
			sring.set_surface_override_material(0, smat)
			sring.visible = false
			pivot.add_child(sring)

			tiles.append({
				"cx": cx,
				"cy": cy,
				"has_mine": false,
				"adj_mines": 0,
				"state": TileState.COVERED,
				"arm_timer": 0.0,
				"sonar_timer": 0.0,
				"pivot": pivot,
				"flip_body": flip_body,
				"slab_mat": slab_mat,
				"bevel": bevel,
				"num_label": num_lbl,
				"pip_label": pip_lbl,
				"flag_node": flag_node,
				"mine_bulb": bulb,
				"sonar_ring": sring,
				"flip_tween": null,
			})

	# 4. 玩家当前瞄准砖块的亮金悬停边框
	_hover_frame = Node3D.new()
	_hover_frame.name = "TileHoverFrame"
	var h_mat := StandardMaterial3D.new()
	h_mat.albedo_color = Color(1.0, 0.88, 0.28)
	h_mat.emission_enabled = true
	h_mat.emission = Color(1.0, 0.86, 0.26)
	h_mat.emission_energy_multiplier = 1.8
	var edge_defs: Array[Dictionary] = [
		{"pos": Vector3(0.0, TILE_H * 0.5 - 0.05, 0.22), "size": Vector3(TILE_W - 0.06, 0.09, 0.08)},
		{"pos": Vector3(0.0, -TILE_H * 0.5 + 0.05, 0.22), "size": Vector3(TILE_W - 0.06, 0.09, 0.08)},
		{"pos": Vector3(-TILE_W * 0.5 + 0.05, 0.0, 0.22), "size": Vector3(0.09, TILE_H - 0.06, 0.08)},
		{"pos": Vector3(TILE_W * 0.5 - 0.05, 0.0, 0.22), "size": Vector3(0.09, TILE_H - 0.06, 0.08)},
	]
	for ed in edge_defs:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = ed["size"]
		m.mesh = bm
		m.position = ed["pos"]
		m.set_surface_override_material(0, h_mat)
		_hover_frame.add_child(m)
	_hover_frame.visible = false
	board_root.add_child(_hover_frame)


func _create_rail_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.70, 0.52, 0.22)
	mat.metallic = 0.78
	mat.roughness = 0.30
	mat.emission_enabled = true
	mat.emission = Color(0.28, 0.78, 0.82)
	mat.emission_energy_multiplier = 0.12
	return mat


func _sync_tile_visual(idx: int, animate_flip: bool, delay: float = 0.0) -> void:
	if idx < 0 or idx >= tiles.size():
		return
	var t: Dictionary = tiles[idx]
	var cx: int = int(t["cx"])
	var cy: int = int(t["cy"])
	var st: int = int(t["state"])
	var flip_body := t["flip_body"] as Node3D
	var slab_mat := t["slab_mat"] as StandardMaterial3D
	var bevel := t["bevel"] as MeshInstance3D
	var num_lbl := t["num_label"] as Label3D
	var pip_lbl := t["pip_label"] as Label3D
	var flag_node := t["flag_node"] as Node3D
	var bulb := t["mine_bulb"] as MeshInstance3D
	var sring := t["sonar_ring"] as MeshInstance3D

	var target_rot_y: float = 0.0
	if st == TileState.REVEALED or st == TileState.DISARMED or st == TileState.DETONATED:
		target_rot_y = PI

	if flip_body != null:
		var old_tw: Tween = t.get("flip_tween") as Tween
		if old_tw != null and old_tw.is_valid():
			old_tw.kill()
		if animate_flip:
			var tw := create_tween()
			if delay > 0.0:
				tw.tween_interval(delay)
			tw.tween_property(flip_body, "rotation:y", target_rot_y, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			t["flip_tween"] = tw
			tiles[idx] = t
		else:
			t["flip_tween"] = null
			tiles[idx] = t
			flip_body.rotation.y = target_rot_y

	var even_checker: bool = ((cx + cy) % 2 == 0)
	if slab_mat != null:
		match st:
			TileState.COVERED:
				slab_mat.albedo_color = Color(0.89, 0.85, 0.75) if even_checker else Color(0.82, 0.78, 0.68)
				slab_mat.emission_enabled = false
			TileState.FLAGGED:
				slab_mat.albedo_color = Color(0.95, 0.76, 0.66)
				slab_mat.emission_enabled = true
				slab_mat.emission = Color(0.88, 0.28, 0.16)
				slab_mat.emission_energy_multiplier = 0.25
			TileState.REVEALED:
				if int(t["adj_mines"]) == 0:
					slab_mat.albedo_color = Color(0.72, 0.90, 0.86) if even_checker else Color(0.66, 0.86, 0.82)
				else:
					slab_mat.albedo_color = Color(0.97, 0.95, 0.90)
				slab_mat.emission_enabled = false
			TileState.ARMING:
				slab_mat.albedo_color = Color(0.95, 0.34, 0.22)
				slab_mat.emission_enabled = true
				slab_mat.emission = Color(1.0, 0.24, 0.12)
				slab_mat.emission_energy_multiplier = 1.4
			TileState.DISARMED:
				slab_mat.albedo_color = Color(0.46, 0.72, 0.76)
				slab_mat.emission_enabled = false
			TileState.DETONATED:
				slab_mat.albedo_color = Color(0.24, 0.22, 0.20)
				slab_mat.emission_enabled = false

	if bevel != null:
		bevel.visible = (st == TileState.COVERED or st == TileState.FLAGGED or st == TileState.ARMING)
	if flag_node != null:
		flag_node.visible = (st == TileState.FLAGGED)
	if bulb != null:
		bulb.visible = (st == TileState.ARMING)
		if not bulb.visible:
			bulb.scale = Vector3.ONE
	if sring != null:
		sring.visible = float(t["sonar_timer"]) > 0.0 and (st == TileState.COVERED or st == TileState.FLAGGED)

	if num_lbl != null and pip_lbl != null:
		if st == TileState.REVEALED:
			var n: int = int(t["adj_mines"])
			if n > 0:
				num_lbl.text = str(n)
				num_lbl.modulate = NUMBER_COLORS[clampi(n, 0, 8)]
				pip_lbl.text = "●".repeat(mini(n, 4)) + (("\n" + "●".repeat(n - 4)) if n > 4 else "")
				pip_lbl.modulate = NUMBER_COLORS[clampi(n, 0, 8)]
			else:
				num_lbl.text = ""
				pip_lbl.text = ""
		elif st == TileState.DISARMED:
			num_lbl.text = "拆"
			num_lbl.modulate = Color(0.92, 0.98, 1.0)
			pip_lbl.text = ""
		elif st == TileState.DETONATED:
			num_lbl.text = "✕"
			num_lbl.modulate = Color(0.96, 0.44, 0.22)
			pip_lbl.text = ""
		else:
			num_lbl.text = ""
			pip_lbl.text = ""


func _update_hover_frame() -> void:
	if _hover_frame == null or player == null:
		return
	var target: Vector2i = find_nearest_tile_in_states(player.global_position, [TileState.COVERED, TileState.FLAGGED, TileState.ARMING], FLAG_REACH)
	_hover_cell = target
	if target.x >= 0:
		_hover_frame.visible = true
		_hover_frame.position = grid_to_world(target.x, target.y)
	else:
		_hover_frame.visible = false


## ------------------------------------------------------------
## 转阶段真空海雾、重置、镜头与 VFX
## ------------------------------------------------------------

func _on_vacuum_alarm() -> void:
	vacuum_active = true
	if player != null and is_instance_valid(player):
		emit_sonar_wave(player.global_position)


func _on_boss_hp_changed(_hp_left: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	vacuum_active = (new_phase >= 2)
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	vacuum_active = false
	_refresh_boss_hud()


## D-72 / T 键脱战复位（保留 permanently_defeated！）
func escape_reset() -> void:
	Engine.time_scale = 1.0
	if player != null and is_instance_valid(player):
		player._clear_swallow_state()
		player.global_position = Vector3(-7.5, 0.85, 0.0)
		player.velocity = Vector3.ZERO
		player.hp = EevoPlayer.MAX_HP
		player.normal_energy = player.max_normal_energy
		player.energy_exhausted = false
		player.stats_changed.emit()
	_clear_projectiles()
	vacuum_active = false
	if boss != null and is_instance_valid(boss):
		boss.escape_reset()
	reset_board(-1, false)
	_refresh_boss_hud()
	_show_toast("已安全脱战回航（通关记录已保留！）", Color(0.56, 0.96, 1.0))


## R 键秒重打（清空通关记录，回 76/76 P1 与全新 12 雷海图）
func full_retry_reset() -> void:
	Engine.time_scale = 1.0
	if player != null and is_instance_valid(player):
		player._clear_swallow_state()
		player.global_position = Vector3(-7.5, 0.85, 0.0)
		player.velocity = Vector3.ZERO
		player.hp = EevoPlayer.MAX_HP
		player.normal_energy = player.max_normal_energy
		player.overcharge_energy = 0.0
		player.energy_exhausted = false
		player.current_state = EevoPlayer.MoveState.NORMAL
		player.stats_changed.emit()
	_clear_projectiles()
	vacuum_active = false
	reshuffle_count = 0
	last_bfs_flipped = 0
	last_chain_count = 0
	last_chain_damage = 0
	_mines_defused_total = 0
	_mines_detonated_total = 0
	if boss != null and is_instance_valid(boss):
		boss.full_retry_reset()
	reset_board(-1, false)
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重开！晴空海图 12 颗水雷重新布阵，首砸必为 0！", Color(0.98, 0.88, 0.42))


func _clear_projectiles() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(node):
			node.queue_free()


func _update_atmosphere(delta: float) -> void:
	if _rail_pulse_timer > 0.0:
		_rail_pulse_timer = maxf(0.0, _rail_pulse_timer - delta)

	if world_env != null and world_env.environment != null:
		var target_bg: Color = _env_mat_vac_bg if vacuum_active else _env_mat_day_bg
		var target_amb: Color = _env_vac_amb if vacuum_active else _env_day_amb
		world_env.environment.background_color = world_env.environment.background_color.lerp(target_bg, minf(1.0, delta * 3.5))
		world_env.environment.ambient_light_color = world_env.environment.ambient_light_color.lerp(target_amb, minf(1.0, delta * 3.5))
		world_env.environment.ambient_light_energy = lerpf(world_env.environment.ambient_light_energy, 0.56 if vacuum_active else 0.82, minf(1.0, delta * 3.5))
	if sun_light != null:
		sun_light.light_energy = lerpf(sun_light.light_energy, 0.65 if vacuum_active else 1.45, minf(1.0, delta * 3.5))

	# 铜轨骨传导脉冲高光
	for i in range(_rail_mats.size()):
		var is_col: bool = (i < GRID_COLS)
		var cell_match: bool = false
		if _rail_pulse_timer > 0.0:
			cell_match = (is_col and i == _rail_pulse_cell.x) or (not is_col and (i - GRID_COLS) == _rail_pulse_cell.y)
		var target_e: float = 2.6 if cell_match else (0.75 if vacuum_active else 0.12)
		_rail_mats[i].emission_energy_multiplier = lerpf(_rail_mats[i].emission_energy_multiplier, target_e, minf(1.0, delta * 8.0))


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
	flash_overlay.color.a = 0.55
	var tw := create_tween()
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.30)


func _spawn_sonar_ring_vfx(center_pos: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.00
	ring.mesh = tm
	ring.rotation.x = deg_to_rad(90.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.32, 0.96, 1.0, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(0.42, 0.96, 0.92)
	mat.emission_energy_multiplier = 2.8
	ring.set_surface_override_material(0, mat)
	add_child(ring)
	ring.global_position = Vector3(center_pos.x, center_pos.y, 0.45)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(5.2, 5.2, 1.0), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.55)
	tw.chain().tween_callback(ring.queue_free)


func _spawn_mine_explosion_vfx(world_pos: Vector3, delay: float) -> void:
	var boom := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.65
	sph.height = 1.30
	boom.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.58, 0.16, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.36, 0.08)
	mat.emission_energy_multiplier = 3.6
	boom.set_surface_override_material(0, mat)
	add_child(boom)
	boom.global_position = Vector3(world_pos.x, world_pos.y, 0.35)
	boom.scale = Vector3.ONE * 0.2
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.tween_property(boom, "scale", Vector3.ONE * 3.1, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.36).set_delay(0.08)
	tw.chain().tween_callback(boom.queue_free)


func _spawn_board_popup(text: String, world_pos: Vector3, color: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 42
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.05, 0.07, 0.10, 0.95)
	lbl.modulate = color
	if _popup_font != null:
		lbl.font = _popup_font
	add_child(lbl)
	lbl.global_position = Vector3(world_pos.x, world_pos.y + 0.85, 0.95)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.05, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.85).set_delay(0.28)
	tw.chain().tween_callback(lbl.queue_free)


## ------------------------------------------------------------
## HUD 刷新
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
		state_label.text = "操作：X/B 掀砖 · Y 插旗/声呐 · LB 拆雷/弹反 · B+LB 踹蟹入雷 · R 重打 · T 脱战"


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	if boss_hp_bar != null:
		boss_hp_bar.max_value = boss.max_hp
		boss_hp_bar.value = boss.hp
	if boss_hp_text != null:
		boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss_phase_label != null:
		boss_phase_label.text = "P2 · 真空海雾" if boss.phase == 2 else "P1 · 晴空海图"
	if board_meta_label != null:
		board_meta_label.text = "余雷 %d/%d · 红旗 %d · 已掀 %d · 第 %d 盘" % [
			get_remaining_active_mines(),
			MINE_COUNT,
			get_flagged_count(),
			get_revealed_count(),
			reshuffle_count + 1,
		]


## 当前盘面已翻开的安全格数量（洗盘后天然归 0，绝不出负数）
func get_revealed_count() -> int:
	var c: int = 0
	for t in tiles:
		if int(t["state"]) == TileState.REVEALED:
			c += 1
	return c


func _show_toast(msg: String, color: Color = Color(0.95, 0.90, 0.44)) -> void:
	if toast_label == null:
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
