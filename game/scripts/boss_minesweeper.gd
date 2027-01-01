class_name BossMinesweeper
extends CharacterBody3D

## F10 · 04「声呐铁鹭 Boss」（潜压测漏鹭 · 升级版）
## 独立老物件人设（D-29）：三足细腿黄铜测漏鹭 + 倾斜瓷白听诊盘头 + 琥珀扫描眼 + 暗红橡胶锤喙 + 尾端暖琥珀/败北柔绿提灯
##
## 血量与转阶段：88 HP = 44 + 44 硬锁转阶段
## - 4 招铁鹭专属花样（告别单调射弹/冲撞/地波/近战！）：
##   1. STETHOSCOPE_SCAN_SWEEP（听诊声波扇扫）：倾斜瓷盘头横扫声波扇锥，扫到 Y 预热实包还会反向引爆 6.2m 蒸汽柱！
##   2. STEAM_GEYSER_RING（引爆泄压喷泉）：重踏三足压迫地下管，按 1-2-3 错拍预告并竖直喷出 6.2m 蒸汽柱（D-87 can_parry=false，需走位穿缝！）
##   3. CATWALK_STALK_SNIPE（钢栅高台俯瞰狙击）：跃上 y=5.0m 钢栅廊道巡视瞄准，错拍抛射可吞蒸汽罐（can_swallow=true · LB 进 D-60），随后俯冲砸向甲板鼓包！
##   4. TRIPLE_LEG_DRUMMING（三足连踏震响）：滑稽三拍连踩 3 只黄铜细腿（1-2-3 贴地涟漪 can_parry=false，需跳跃躲避！），同时震醒/补活附近蒸汽鼓包！
## - 保留经典互动：
##   - PISTON_DASH（D-83 红激光活塞重冲 → B+LB 重钟顶滑撞 ORANGE_BOUNCE 橙墙横扫整条蒸汽管链爆！）
##   - PRESSURE_LOB（高抛可吞铆钉弹 → LB 轻弹反进 D-60！）
##   - LISTEN_LUMP / PECK_LUMP（伏头测听鼓包 → 趁机 Y 预热骗它自爆！）
##   - OVERHEAD_DROP（P2 钢栅高空跃砸）

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal vacuum_alarm_triggered
signal skid_started(launch_vel: Vector3)
signal defeated_signal
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)

enum BossState {
	PATROL,
	CALIPER_JAB_TELEGRAPH,
	CALIPER_JAB_ACTIVE,
	PRESSURE_LOB_TELEGRAPH,
	PRESSURE_LOB_FIRE,
	SEED_SEAM_PRESSURE,
	LISTEN_LUMP,
	PECK_LUMP,
	PISTON_DASH_TELEGRAPH,
	PISTON_DASH_ACTIVE,
	OVERHEAD_HOP_UP,
	OVERHEAD_AIM,
	OVERHEAD_DROP,
	STETHOSCOPE_SCAN_SWEEP,
	STEAM_GEYSER_RING,
	CATWALK_STALK_SNIPE,
	TRIPLE_LEG_DRUMMING,
	SKIDDING,
	STUNNED,
	VACUUM_ALARM,
	DEFEATED,
}


## D-87 不可弹反贴地声波/涟漪/蒸汽喷泉危险体（绝不加入 enemy_projectiles 组，强制跳跃/走位躲避！）
class UnparryableDeckHazard extends Area3D:
	var can_parry: bool = false
	var can_swallow: bool = false
	var hazard_kind: StringName = &"ground_ripple"
	var owner_enemy: Node3D = null
	var dir_x: float = 0.0
	var move_speed: float = 0.0
	var telegraph_left: float = 0.0
	var telegraph_initial: float = 0.55
	var active_left: float = 0.45
	var arena_min_x: float = -15.2
	var arena_max_x: float = 15.2
	var pillar_height: float = 6.2
	var hit_half_width: float = 1.15
	var damage_player: int = 1
	var _dealt_player: bool = false
	var _dealt_boss: bool = false
	var _visual_root: Node3D = null
	var _mat: StandardMaterial3D = null
	var _core_mesh: MeshInstance3D = null
	var _telegraph_ring: MeshInstance3D = null
	var _countdown_ring: MeshInstance3D = null
	var _col: CollisionShape3D = null
	var _arena_ctrl: Node = null
	var _label_font: Font = null

	func _init() -> void:
		can_parry = false
		can_swallow = false

	func _ready() -> void:
		add_to_group(&"unparryable_hazards")
		collision_layer = 0
		collision_mask = 1
		body_entered.connect(_on_body_entered)

	func setup_ripple(start_pos: Vector3, direction_x: float, spd: float, owner_node: Node3D) -> void:
		hazard_kind = &"ground_ripple"
		dir_x = 1.0 if direction_x >= 0.0 else -1.0
		move_speed = spd
		owner_enemy = owner_node
		telegraph_left = 0.0
		active_left = 2.6
		global_position = Vector3(start_pos.x, 0.0, 0.0)
		_build_ripple_visual()

	func setup_geyser(geyser_x: float, delay_sec: float, owner_node: Node3D, ctrl: Node, beat_idx: int, label_font: Font = null) -> void:
		hazard_kind = &"steam_geyser"
		owner_enemy = owner_node
		_arena_ctrl = ctrl
		_label_font = label_font
		telegraph_left = delay_sec
		telegraph_initial = maxf(0.1, delay_sec)
		active_left = 0.56
		pillar_height = 6.2
		hit_half_width = 1.35
		global_position = Vector3(geyser_x, 0.0, 0.0)
		_build_geyser_visual(beat_idx, label_font)

	func _build_ripple_visual() -> void:
		_col = CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.95, 0.82, 2.2)
		_col.shape = box
		_col.position = Vector3(0.0, 0.41, 0.0)
		add_child(_col)

		_visual_root = Node3D.new()
		add_child(_visual_root)

		var wave := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.left_to_right = 0.25 if dir_x >= 0.0 else 0.75
		prism.size = Vector3(1.15, 0.78, 1.5)
		wave.mesh = prism
		wave.position = Vector3(0.0, 0.39, 0.15)
		_mat = StandardMaterial3D.new()
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.albedo_color = Color(0.96, 0.44, 0.20, 0.90)
		wave.set_surface_override_material(0, _mat)
		_visual_root.add_child(wave)

		var stripe := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(0.18, 0.72, 1.6)
		stripe.mesh = sbox
		stripe.position = Vector3(dir_x * 0.28, 0.36, 0.2)
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = Color(1.0, 0.90, 0.65, 0.92)
		stripe.set_surface_override_material(0, smat)
		_visual_root.add_child(stripe)

	func _build_geyser_visual(beat_idx: int, label_font: Font = null) -> void:
		_col = CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(hit_half_width * 2.0, pillar_height, 2.4)
		_col.shape = box
		_col.position = Vector3(0.0, pillar_height * 0.5, 0.0)
		_col.disabled = true
		add_child(_col)

		_visual_root = Node3D.new()
		add_child(_visual_root)

		_telegraph_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.85
		tm.outer_radius = 1.25
		_telegraph_ring.mesh = tm
		_telegraph_ring.rotation.x = deg_to_rad(90.0)
		_telegraph_ring.position = Vector3(0.0, 0.14, 0.22)
		var rmat := StandardMaterial3D.new()
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.albedo_color = Color(1.0, 0.56, 0.16, 0.88)
		_telegraph_ring.set_surface_override_material(0, rmat)
		_visual_root.add_child(_telegraph_ring)

		# 收缩倒计时外环（一眼看准即将喷发的瞬间！）
		_countdown_ring = MeshInstance3D.new()
		var cd_tm := TorusMesh.new()
		cd_tm.inner_radius = 0.94
		cd_tm.outer_radius = 1.06
		_countdown_ring.mesh = cd_tm
		_countdown_ring.rotation.x = deg_to_rad(90.0)
		_countdown_ring.position = Vector3(0.0, 0.20, 0.26)
		var cd_mat := StandardMaterial3D.new()
		cd_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cd_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cd_mat.albedo_color = Color(1.0, 0.92, 0.42, 0.90)
		_countdown_ring.set_surface_override_material(0, cd_mat)
		_countdown_ring.scale = Vector3(2.2, 2.2, 1.0)
		_visual_root.add_child(_countdown_ring)

		# 预告竖向细光柱（一眼看清喷泉将竖直冲到 6.2m！）
		var preview_col := MeshInstance3D.new()
		var pcyl := CylinderMesh.new()
		pcyl.top_radius = 0.55
		pcyl.bottom_radius = 0.45
		pcyl.height = pillar_height
		preview_col.mesh = pcyl
		preview_col.position = Vector3(0.0, pillar_height * 0.5, 0.05)
		_mat = StandardMaterial3D.new()
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.albedo_color = Color(1.0, 0.72, 0.24, 0.22)
		preview_col.set_surface_override_material(0, _mat)
		_visual_root.add_child(preview_col)

		var lbl := Label3D.new()
		lbl.text = "喷 %d" % beat_idx
		lbl.font_size = 38
		lbl.pixel_size = 0.011
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.modulate = Color(1.0, 0.88, 0.36)
		lbl.outline_size = 7
		lbl.outline_modulate = Color(0.06, 0.08, 0.10, 0.95)
		lbl.position = Vector3(0.0, 1.35, 0.45)
		if label_font != null:
			lbl.font = label_font
		_visual_root.add_child(lbl)

		# 真正爆发时亮起的白金高柱内芯（搭配管槽外焰柱，层次清晰不过曝）
		_core_mesh = MeshInstance3D.new()
		var ccyl := CylinderMesh.new()
		ccyl.top_radius = 0.84
		ccyl.bottom_radius = 0.52
		ccyl.height = pillar_height
		_core_mesh.mesh = ccyl
		_core_mesh.position = Vector3(0.0, pillar_height * 0.5, 0.30)
		var cmat := StandardMaterial3D.new()
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.albedo_color = Color(1.0, 0.96, 0.78, 0.82)
		_core_mesh.set_surface_override_material(0, cmat)
		_core_mesh.visible = false
		_visual_root.add_child(_core_mesh)

	func _physics_process(delta: float) -> void:
		if hazard_kind == &"ground_ripple":
			global_position.x += dir_x * move_speed * delta
			global_position.y = 0.0
			global_position.z = 0.0
			active_left -= delta
			if active_left <= 0.0 or global_position.x < arena_min_x or global_position.x > arena_max_x:
				queue_free()
			return

		# steam_geyser
		if telegraph_left > 0.0:
			telegraph_left -= delta
			var ratio: float = clampf(telegraph_left / maxf(0.1, telegraph_initial), 0.0, 1.0)
			if _telegraph_ring != null:
				var s: float = 0.88 + 0.26 * sin(telegraph_left * 22.0)
				_telegraph_ring.scale = Vector3(s, s, 1.0)
			if _countdown_ring != null:
				var cs: float = lerpf(0.95, 2.25, ratio)
				_countdown_ring.scale = Vector3(cs, cs, 1.0)
			if _mat != null:
				_mat.albedo_color.a = clampf(0.16 + (1.0 - ratio) * 0.36, 0.16, 0.52)
			if telegraph_left <= 0.0:
				_erupt()
			return

		active_left -= delta
		if _core_mesh != null:
			var cmat := _core_mesh.get_surface_override_material(0) as StandardMaterial3D
			if cmat != null:
				cmat.albedo_color.a = clampf(active_left / 0.45, 0.0, 0.95)
		if active_left <= 0.0:
			queue_free()

	func _erupt() -> void:
		if _col != null:
			_col.disabled = false
		if _core_mesh != null:
			_core_mesh.visible = true
		if _countdown_ring != null:
			_countdown_ring.visible = false
		if _mat != null:
			_mat.albedo_color = Color(1.0, 0.64, 0.18, 0.22)
		if _arena_ctrl != null and _arena_ctrl.has_method("on_geyser_column_erupted"):
			_arena_ctrl.call("on_geyser_column_erupted", global_position.x)
		# 同时检查若玩家就在喷口上立刻轻惩，否则可走位躲避
		if _arena_ctrl != null and is_instance_valid(_arena_ctrl) and "player" in _arena_ctrl:
			var p: Node3D = _arena_ctrl.get("player") as Node3D
			if p != null and is_instance_valid(p):
				if absf(p.global_position.x - global_position.x) <= hit_half_width and p.global_position.y <= pillar_height:
					_try_hit_player(p)
		# 若该喷柱恰好穿过 Boss 预热爆点，双向反伤交给 controller
		if not _dealt_boss:
			_dealt_boss = true

	func _on_body_entered(body: Node3D) -> void:
		if is_queued_for_deletion() or body == owner_enemy:
			return
		if body.is_in_group(&"player"):
			_try_hit_player(body)

	func _try_hit_player(body: Node3D) -> void:
		if _dealt_player:
			return
		if body.has_method("take_damage"):
			_dealt_player = true
			var push_x: float = dir_x if absf(dir_x) > 0.1 else (1.0 if body.global_position.x >= global_position.x else -1.0)
			body.call("take_damage", damage_player, Vector3(push_x, 0.7, 0.0), hazard_kind)
			_spawn_unparryable_hint(body.global_position + Vector3(0.0, 1.25, 0.6))
			if hazard_kind == &"ground_ripple":
				queue_free()

	func _spawn_unparryable_hint(pos: Vector3) -> void:
		var host: Node = get_parent()
		if host == null:
			return
		var lbl := Label3D.new()
		lbl.text = "不可弹反! 跳躲" if hazard_kind == &"ground_ripple" else "不可弹反! 穿缝躲"
		lbl.font_size = 38
		lbl.pixel_size = 0.011
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.outline_size = 7
		lbl.outline_modulate = Color(0.05, 0.07, 0.10, 0.95)
		lbl.modulate = Color(1.0, 0.56, 0.24)
		if _label_font != null:
			lbl.font = _label_font
		host.add_child(lbl)
		lbl.global_position = pos
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(lbl, "global_position:y", pos.y + 0.85, 0.72)
		tw.tween_property(lbl, "modulate:a", 0.0, 0.72).set_delay(0.20)
		tw.chain().tween_callback(lbl.queue_free)


## 高台狙击抛射的可吞蒸汽罐（继承 EnemyProjectile，can_swallow=true → 仅 LB 轻弹反触发 D-60！）
class ArcingSteamCanister extends EnemyProjectile:
	var gravity_accel: float = 19.5

	func _init() -> void:
		can_swallow = true
		damage = 1
		hit_source = &"swallow_shot"

	func _physics_process(delta: float) -> void:
		if not is_player_reflected:
			velocity.y -= gravity_accel * delta
		super._physics_process(delta)
		if global_position.y < -0.6:
			queue_free()


const MAX_HP: int = 88
const PHASE_2_THRESHOLD: int = 44

const ARENA_MIN_X: float = -14.75
const ARENA_MAX_X: float = 14.75
const ARENA_MIN_Y: float = 0.0
const ARENA_MAX_Y: float = 13.5
const CATWALK_Y: float = 5.0
const HIT_CENTER_OFFSET_Y: float = 1.65

const MOVE_CYCLE_P1: Array[StringName] = [
	&"STETHOSCOPE_SCAN_SWEEP",
	&"CALIPER_JAB",
	&"TRIPLE_LEG_DRUMMING",
	&"STEAM_GEYSER_RING",
	&"PISTON_DASH",
	&"CATWALK_STALK_SNIPE",
	&"LISTEN_AND_PECK",
	&"PRESSURE_LOB",
]

const MOVE_CYCLE_P2: Array[StringName] = [
	&"CATWALK_STALK_SNIPE",
	&"CALIPER_JAB",
	&"STEAM_GEYSER_RING",
	&"STETHOSCOPE_SCAN_SWEEP",
	&"PISTON_DASH",
	&"TRIPLE_LEG_DRUMMING",
	&"OVERHEAD_DROP",
	&"LISTEN_AND_PECK",
	&"PRESSURE_LOB",
]

const PATROL_SPEED_P1: float = 4.0
const PATROL_SPEED_P2: float = 4.9
const CALIPER_TELEGRAPH_P1: float = 0.58
const CALIPER_TELEGRAPH_P2: float = 0.48
const CALIPER_JAB_SPEED: float = 12.6
const PISTON_TELEGRAPH_P1: float = 0.95
const PISTON_TELEGRAPH_P2: float = 0.82
const PISTON_DASH_SPEED_P1: float = 20.5
const PISTON_DASH_SPEED_P2: float = 23.5
const SKID_LAUNCH_SPEED: float = 24.5
const SKID_MAX_DURATION: float = 2.05
const NORMAL_GRAVITY: float = 34.0
const RIVET_SPEED: float = 8.4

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
var gravity_scale: float = 1.0

# 新 4 招内部子状态 / 观测计数器（供冒烟测试与表现联动）
var last_sweep_ignited_lumps: int = 0
var last_geyser_wave_count: int = 0
var last_snipe_shots_fired: int = 0
var last_snipe_did_aim: bool = false
var last_drum_beats_done: int = 0
var soot_face_timer: float = 0.0
var completed_moves: Array[StringName] = []

var _player_ref: Node3D = null
var _arena_ctrl: Node = null
var _facing: float = -1.0
var _state_timer: float = 0.0
var _move_idx: int = 0
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _anim_time: float = 0.0
var _charge_dir: float = -1.0
var _lob_shots_left: int = 0
var _lob_shot_cd: float = 0.0
var _target_lump_id: int = -1
var _target_lump_x: float = 0.0
var _overhead_target_x: float = 0.0
var _skid_timer: float = 0.0
var _skid_wall_bounces: int = 0
var _skid_pipe_damage_dealt: int = 0
var _skid_wall_bounce_cd: float = 0.0
var _spawn_pos: Vector3 = Vector3(6.8, 0.0, 0.0)
var _popup_font: SystemFont = null

# 新 4 招运行变量
var _sweep_phase: int = 0 # 0=telegraph, 1=sweeping
var _sweep_progress: float = 0.0
var _sweep_start_x: float = 0.0
var _sweep_end_x: float = 0.0
var _sweep_current_x: float = 0.0
var _sweep_hit_lumps: Dictionary = {}
var _geyser_spawned: bool = false
var _snipe_subphase: StringName = &"leap" # leap / stalk / dive
var _snipe_shots_left: int = 0
var _snipe_shot_cd: float = 0.0
var _snipe_stalk_dir: float = 1.0
var _snipe_dive_x: float = 0.0
var _drum_beat_idx: int = 0
var _drum_beat_timer: float = 0.0
var _drum_active_leg: int = -1

# 纯几何黄铜铁鹭模型子节点
var _model_root: Node3D = null
var _body_pivot: Node3D = null
var _neck_pivot: Node3D = null
var _head_pivot: Node3D = null
var _beak_pivot: Node3D = null
var _dish_eye_mat: StandardMaterial3D = null
var _tail_lamp_mat: StandardMaterial3D = null
var _tail_light: OmniLight3D = null
var _brass_mat: StandardMaterial3D = null
var _dish_mat: StandardMaterial3D = null
var _rubber_mat: StandardMaterial3D = null
var _steel_mat: StandardMaterial3D = null
var _legs: Array[Node3D] = []
var _leg_calfs: Array[Node3D] = []
var _telegraph_crest: Label3D = null
var _red_laser: MeshInstance3D = null
var _laser_mat: StandardMaterial3D = null
var _drop_laser: MeshInstance3D = null
var _skid_aura: MeshInstance3D = null
var _listen_beam: MeshInstance3D = null
var _scan_cone: MeshInstance3D = null
var _scan_cone_mat: StandardMaterial3D = null
var _scan_deck_disc: MeshInstance3D = null
var _prev_pos_y: float = 0.0
var _catwalk_hatch_fired: bool = false
var _soot_puff_cd: float = 0.0

var _base_brass_color := Color(0.84, 0.65, 0.28)
var _base_dish_color := Color(0.93, 0.95, 0.94)
var _base_rubber_color := Color(0.56, 0.14, 0.14)


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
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


## D-85 / D-92：按舱室重力倍率缩放铁鹭滞空物理（默认 1.0g 不变）
func set_chamber_gravity(gravity_g: float) -> void:
	gravity_scale = clampf(gravity_g, 0.0, 2.0)


## 铁鹭被自己引爆的蒸汽管炸花瓷盘脸（滑稽记忆点！）
func trigger_soot_face(duration: float = 2.2) -> void:
	soot_face_timer = maxf(soot_face_timer, duration)
	_soot_puff_cd = 0.0
	_spawn_boss_popup("咳咳! 炸花脸!", Color(0.84, 0.88, 0.90))


func get_attack_weight() -> StringName:
	return attack_weight


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)


func get_hit_half_extents() -> Vector2:
	return Vector2(1.15, 1.55)


func allows_safe_bounce() -> bool:
	return true


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 10.2, "grant_overcharge": true}


func get_skid_wall_bounces() -> int:
	return _skid_wall_bounces


func get_skid_pipe_damage_dealt() -> int:
	return _skid_pipe_damage_dealt


func add_skid_pipe_damage(dmg: int) -> void:
	_skid_pipe_damage_dealt += dmg


func get_state_label() -> String:
	match state:
		BossState.PATROL:
			return "测漏巡航"
		BossState.CALIPER_JAB_TELEGRAPH, BossState.CALIPER_JAB_ACTIVE:
			return "橡胶锤喙轻啄 (轻 LB 弹反!)"
		BossState.PRESSURE_LOB_TELEGRAPH, BossState.PRESSURE_LOB_FIRE:
			return "高抛铆钉弹 (LB 吞弹!)"
		BossState.SEED_SEAM_PRESSURE:
			return "踏板补埋鼓包"
		BossState.LISTEN_LUMP:
			return "听诊盘测听中 (趁机 Y 预热实包!)"
		BossState.PECK_LUMP:
			return "铁喙试啄鼓包"
		BossState.PISTON_DASH_TELEGRAPH, BossState.PISTON_DASH_ACTIVE:
			return "D-83 红激光活塞重冲 (B+LB 弹滑弹橙墙!)"
		BossState.OVERHEAD_HOP_UP, BossState.OVERHEAD_AIM, BossState.OVERHEAD_DROP:
			return "钢栅廊道跃砸!"
		BossState.STETHOSCOPE_SCAN_SWEEP:
			return "听诊声波扇扫 (会引爆预热管!)"
		BossState.STEAM_GEYSER_RING:
			return "引爆泄压喷泉 (走位穿缝!)"
		BossState.CATWALK_STALK_SNIPE:
			return "高台俯瞰狙击 (LB 吞蒸汽罐!)"
		BossState.TRIPLE_LEG_DRUMMING:
			return "三足连踏震响 (跳躲涟漪!)"
		BossState.SKIDDING:
			return "细腿失衡打滑撞墙扫管!"
		BossState.STUNNED:
			return "眩晕破防!"
		BossState.VACUUM_ALARM:
			return "P2 真空抽气警报!"
		BossState.DEFEATED:
			return "提灯绿光鞠躬致意"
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


## 构建「潜压测漏鹭」纯几何复古模型：三足细长铰接腿 + 黄铜窄躯干 + 倾斜瓷白听诊盘头 + 琥珀扫描眼 + 暗红橡胶锤喙 + 琥珀尾灯
func _build_collision_and_model() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = Vector3(1.85, 3.1, 1.35)
		col.shape = box
		col.position = Vector3(0.0, 1.55, 0.0)
		add_child(col)

	if get_node_or_null("ModelRoot") != null:
		return

	_model_root = Node3D.new()
	_model_root.name = "ModelRoot"
	add_child(_model_root)

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = _base_brass_color
	_brass_mat.metallic = 0.78
	_brass_mat.roughness = 0.28

	_dish_mat = StandardMaterial3D.new()
	_dish_mat.albedo_color = _base_dish_color
	_dish_mat.roughness = 0.24
	_dish_mat.metallic = 0.12

	_rubber_mat = StandardMaterial3D.new()
	_rubber_mat.albedo_color = _base_rubber_color
	_rubber_mat.roughness = 0.72

	_steel_mat = StandardMaterial3D.new()
	_steel_mat.albedo_color = Color(0.24, 0.30, 0.34)
	_steel_mat.metallic = 0.82
	_steel_mat.roughness = 0.30

	_tail_lamp_mat = StandardMaterial3D.new()
	_tail_lamp_mat.albedo_color = Color(1.0, 0.74, 0.22)
	_tail_lamp_mat.emission_enabled = true
	_tail_lamp_mat.emission = Color(1.0, 0.66, 0.16)
	_tail_lamp_mat.emission_energy_multiplier = 2.6

	var dark_ring_mat := StandardMaterial3D.new()
	dark_ring_mat.albedo_color = Color(0.14, 0.18, 0.20)
	dark_ring_mat.metallic = 0.6
	dark_ring_mat.roughness = 0.45

	# 1. 三足细长铰接腿（前左右双腿 + 后稳定第三足，辨识度极高的修长剪影！）
	_legs.clear()
	_leg_calfs.clear()
	var leg_offsets: Array[Vector3] = [
		Vector3(0.32, 1.55, 0.28),
		Vector3(0.24, 1.55, -0.28),
		Vector3(-0.46, 1.55, 0.0),
	]
	for i in range(leg_offsets.size()):
		var hip := Node3D.new()
		hip.name = "LegHip_%d" % i
		hip.position = leg_offsets[i]
		_model_root.add_child(hip)

		var thigh := MeshInstance3D.new()
		var t_mesh := CylinderMesh.new()
		t_mesh.top_radius = 0.075
		t_mesh.bottom_radius = 0.055
		t_mesh.height = 0.90
		thigh.mesh = t_mesh
		thigh.position = Vector3(0.0, -0.42, 0.0)
		thigh.set_surface_override_material(0, _brass_mat)
		hip.add_child(thigh)

		var knee_ball := MeshInstance3D.new()
		var k_mesh := SphereMesh.new()
		k_mesh.radius = 0.10
		k_mesh.height = 0.20
		knee_ball.mesh = k_mesh
		knee_ball.position = Vector3(0.0, -0.84, 0.0)
		knee_ball.set_surface_override_material(0, _steel_mat)
		hip.add_child(knee_ball)

		var calf_pivot := Node3D.new()
		calf_pivot.position = Vector3(0.0, -0.84, 0.0)
		hip.add_child(calf_pivot)

		var calf := MeshInstance3D.new()
		var c_mesh := CylinderMesh.new()
		c_mesh.top_radius = 0.05
		c_mesh.bottom_radius = 0.038
		c_mesh.height = 0.80
		calf.mesh = c_mesh
		calf.position = Vector3(0.0, -0.38, 0.0)
		calf.set_surface_override_material(0, _steel_mat)
		calf_pivot.add_child(calf)

		var foot := MeshInstance3D.new()
		var f_mesh := BoxMesh.new()
		f_mesh.size = Vector3(0.36, 0.08, 0.18)
		foot.mesh = f_mesh
		foot.position = Vector3(0.08, -0.74, 0.0)
		foot.set_surface_override_material(0, _rubber_mat)
		calf_pivot.add_child(foot)

		_legs.append(hip)
		_leg_calfs.append(calf_pivot)

	# 2. 黄铜机身躯干与尾端提灯
	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_body_pivot.position = Vector3(0.0, 1.72, 0.0)
	_model_root.add_child(_body_pivot)

	var torso := MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.48
	torso_mesh.height = 1.48
	torso.mesh = torso_mesh
	torso.rotation.z = deg_to_rad(68.0)
	torso.set_surface_override_material(0, _brass_mat)
	_body_pivot.add_child(torso)

	var chest_ring := MeshInstance3D.new()
	var cr_mesh := TorusMesh.new()
	cr_mesh.inner_radius = 0.40
	cr_mesh.outer_radius = 0.50
	chest_ring.mesh = cr_mesh
	chest_ring.rotation.y = deg_to_rad(90.0)
	chest_ring.position = Vector3(0.34, 0.10, 0.0)
	chest_ring.set_surface_override_material(0, _steel_mat)
	_body_pivot.add_child(chest_ring)

	# 尾端暖琥珀发光提灯（败北时切柔和绿光！）
	var tail_arm := MeshInstance3D.new()
	var ta_mesh := BoxMesh.new()
	ta_mesh.size = Vector3(0.62, 0.09, 0.09)
	tail_arm.mesh = ta_mesh
	tail_arm.position = Vector3(-0.82, 0.24, 0.0)
	tail_arm.rotation.z = deg_to_rad(-24.0)
	tail_arm.set_surface_override_material(0, _steel_mat)
	_body_pivot.add_child(tail_arm)

	var tail_lamp := MeshInstance3D.new()
	var tl_mesh := SphereMesh.new()
	tl_mesh.radius = 0.25
	tl_mesh.height = 0.50
	tail_lamp.mesh = tl_mesh
	tail_lamp.position = Vector3(-1.12, 0.34, 0.0)
	tail_lamp.set_surface_override_material(0, _tail_lamp_mat)
	_body_pivot.add_child(tail_lamp)

	var lamp_cage := MeshInstance3D.new()
	var lc_mesh := TorusMesh.new()
	lc_mesh.inner_radius = 0.22
	lc_mesh.outer_radius = 0.28
	lamp_cage.mesh = lc_mesh
	lamp_cage.position = Vector3(-1.12, 0.34, 0.0)
	lamp_cage.set_surface_override_material(0, dark_ring_mat)
	_body_pivot.add_child(lamp_cage)

	_tail_light = OmniLight3D.new()
	_tail_light.position = Vector3(-1.12, 0.34, 0.35)
	_tail_light.light_color = Color(1.0, 0.72, 0.24)
	_tail_light.light_energy = 1.8
	_tail_light.omni_range = 6.5
	_body_pivot.add_child(_tail_light)

	# 3. 长弯脖 + 倾斜瓷白听诊盘头 + 琥珀扫描眸 + 暗红橡胶锤喙
	_neck_pivot = Node3D.new()
	_neck_pivot.name = "NeckPivot"
	_neck_pivot.position = Vector3(0.56, 0.26, 0.0)
	_body_pivot.add_child(_neck_pivot)

	var neck := MeshInstance3D.new()
	var n_mesh := CylinderMesh.new()
	n_mesh.top_radius = 0.085
	n_mesh.bottom_radius = 0.13
	n_mesh.height = 1.45
	neck.mesh = n_mesh
	neck.position = Vector3(0.18, 0.68, 0.0)
	neck.rotation.z = deg_to_rad(-16.0)
	neck.set_surface_override_material(0, _brass_mat)
	_neck_pivot.add_child(neck)

	_head_pivot = Node3D.new()
	_head_pivot.name = "HeadPivot"
	_head_pivot.position = Vector3(0.38, 1.38, 0.0)
	_neck_pivot.add_child(_head_pivot)

	# 倾斜的瓷白听诊盘头
	var dish := MeshInstance3D.new()
	var d_mesh := CylinderMesh.new()
	d_mesh.top_radius = 0.50
	d_mesh.bottom_radius = 0.44
	d_mesh.height = 0.18
	d_mesh.radial_segments = 24
	dish.mesh = d_mesh
	dish.rotation = Vector3(0.0, 0.0, deg_to_rad(-62.0))
	dish.set_surface_override_material(0, _dish_mat)
	_head_pivot.add_child(dish)

	var dish_rim := MeshInstance3D.new()
	var dr_mesh := TorusMesh.new()
	dr_mesh.inner_radius = 0.44
	dr_mesh.outer_radius = 0.52
	dish_rim.mesh = dr_mesh
	dish_rim.rotation = Vector3(0.0, deg_to_rad(90.0), deg_to_rad(28.0))
	dish_rim.set_surface_override_material(0, _brass_mat)
	_head_pivot.add_child(dish_rim)

	var membrane := MeshInstance3D.new()
	var m_mesh := CylinderMesh.new()
	m_mesh.top_radius = 0.34
	m_mesh.bottom_radius = 0.34
	m_mesh.height = 0.06
	membrane.mesh = m_mesh
	membrane.position = Vector3(0.09, -0.04, 0.0)
	membrane.rotation = Vector3(0.0, 0.0, deg_to_rad(-62.0))
	membrane.set_surface_override_material(0, dark_ring_mat)
	_head_pivot.add_child(membrane)

	# 琥珀发光单眼（听诊盘中心，高台狙击和声波扇扫时明显高亮巡视！）
	var dish_eye := MeshInstance3D.new()
	var e_mesh := SphereMesh.new()
	e_mesh.radius = 0.17
	e_mesh.height = 0.34
	dish_eye.mesh = e_mesh
	dish_eye.position = Vector3(0.18, -0.06, 0.16)
	_dish_eye_mat = StandardMaterial3D.new()
	_dish_eye_mat.albedo_color = Color(1.0, 0.78, 0.22)
	_dish_eye_mat.emission_enabled = true
	_dish_eye_mat.emission = Color(1.0, 0.72, 0.16)
	_dish_eye_mat.emission_energy_multiplier = 2.6
	dish_eye.set_surface_override_material(0, _dish_eye_mat)
	_head_pivot.add_child(dish_eye)

	# 暗红橡胶锤喙
	_beak_pivot = Node3D.new()
	_beak_pivot.name = "BeakPivot"
	_beak_pivot.position = Vector3(0.24, -0.06, 0.0)
	_head_pivot.add_child(_beak_pivot)

	var beak_rod := MeshInstance3D.new()
	var br_mesh := BoxMesh.new()
	br_mesh.size = Vector3(0.95, 0.10, 0.10)
	beak_rod.mesh = br_mesh
	beak_rod.position = Vector3(0.46, 0.0, 0.0)
	beak_rod.set_surface_override_material(0, _steel_mat)
	_beak_pivot.add_child(beak_rod)

	var mallet := MeshInstance3D.new()
	var ml_mesh := CylinderMesh.new()
	ml_mesh.top_radius = 0.18
	ml_mesh.bottom_radius = 0.18
	ml_mesh.height = 0.42
	mallet.mesh = ml_mesh
	mallet.position = Vector3(0.96, -0.03, 0.0)
	mallet.set_surface_override_material(0, _rubber_mat)
	_beak_pivot.add_child(mallet)

	# 4. 听诊声波锥光束（LISTEN_LUMP 专用）
	_listen_beam = MeshInstance3D.new()
	var lb_mesh := CylinderMesh.new()
	lb_mesh.top_radius = 0.18
	lb_mesh.bottom_radius = 0.72
	lb_mesh.height = 2.6
	_listen_beam.mesh = lb_mesh
	var lb_mat := StandardMaterial3D.new()
	lb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lb_mat.albedo_color = Color(1.0, 0.80, 0.24, 0.34)
	_listen_beam.set_surface_override_material(0, lb_mat)
	_listen_beam.position = Vector3(0.95, 1.35, 0.20)
	_listen_beam.visible = false
	_model_root.add_child(_listen_beam)

	# 5. 听诊声波扇扫光锥（top_level 世界坐标连接瓷盘头与甲板扫描点！半径贴合实际判定 ±0.92m）
	_scan_cone = MeshInstance3D.new()
	_scan_cone.name = "StethoscopeScanCone"
	_scan_cone.top_level = true
	var sc_mesh := CylinderMesh.new()
	sc_mesh.top_radius = 0.22
	sc_mesh.bottom_radius = 1.12
	sc_mesh.height = 1.0
	_scan_cone.mesh = sc_mesh
	_scan_cone_mat = StandardMaterial3D.new()
	_scan_cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_scan_cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_scan_cone_mat.albedo_color = Color(0.28, 0.96, 1.0, 0.42)
	_scan_cone.set_surface_override_material(0, _scan_cone_mat)
	_scan_cone.visible = false
	add_child(_scan_cone)

	# 地面精确扫击接触圈（与玩家受击半径 ±0.92m 严丝合缝！）
	_scan_deck_disc = MeshInstance3D.new()
	_scan_deck_disc.name = "ScanDeckDisc"
	_scan_deck_disc.top_level = true
	var sd_mesh := TorusMesh.new()
	sd_mesh.inner_radius = 0.68
	sd_mesh.outer_radius = 0.96
	_scan_deck_disc.mesh = sd_mesh
	_scan_deck_disc.rotation.x = deg_to_rad(90.0)
	var sd_mat := StandardMaterial3D.new()
	sd_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sd_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sd_mat.albedo_color = Color(0.42, 0.98, 1.0, 0.92)
	_scan_deck_disc.set_surface_override_material(0, sd_mat)
	_scan_deck_disc.visible = false
	add_child(_scan_deck_disc)

	# 6. D-83 红色激光锁定线
	_red_laser = MeshInstance3D.new()
	_red_laser.name = "D83RedLaser"
	_red_laser.top_level = true
	var laser_box := BoxMesh.new()
	laser_box.size = Vector3(1.0, 0.09, 0.09)
	_red_laser.mesh = laser_box
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.albedo_color = Color(1.0, 0.16, 0.14, 0.92)
	_red_laser.set_surface_override_material(0, _laser_mat)
	_red_laser.visible = false
	add_child(_red_laser)

	# 7. P2 钢栅廊道 OVERHEAD_DROP / 狙击俯冲垂直红线预告
	_drop_laser = MeshInstance3D.new()
	_drop_laser.name = "OverheadDropLaser"
	_drop_laser.top_level = true
	var d_box := BoxMesh.new()
	d_box.size = Vector3(0.24, 5.4, 0.10)
	_drop_laser.mesh = d_box
	var d_mat := StandardMaterial3D.new()
	d_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d_mat.albedo_color = Color(1.0, 0.34, 0.16, 0.56)
	_drop_laser.set_surface_override_material(0, d_mat)
	_drop_laser.visible = false
	add_child(_drop_laser)

	# 8. 头顶蓄力提示标签
	_telegraph_crest = Label3D.new()
	_telegraph_crest.text = ""
	_telegraph_crest.font_size = 42
	_telegraph_crest.pixel_size = 0.012
	_telegraph_crest.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_telegraph_crest.no_depth_test = true
	_telegraph_crest.outline_size = 8
	_telegraph_crest.outline_modulate = Color(0.05, 0.08, 0.10, 0.95)
	_telegraph_crest.position = Vector3(0.0, 4.15, 0.35)
	if _popup_font != null:
		_telegraph_crest.font = _popup_font
	add_child(_telegraph_crest)

	# 9. B+LB 失衡打滑青金光环
	_skid_aura = MeshInstance3D.new()
	var aura_mesh := TorusMesh.new()
	aura_mesh.inner_radius = 1.25
	aura_mesh.outer_radius = 1.50
	_skid_aura.mesh = aura_mesh
	_skid_aura.position = Vector3(0.0, 1.55, 0.0)
	_skid_aura.rotation.x = deg_to_rad(90.0)
	var aura_mat := StandardMaterial3D.new()
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.albedo_color = Color(0.32, 0.96, 1.0, 0.85)
	_skid_aura.set_surface_override_material(0, aura_mat)
	_skid_aura.visible = false
	add_child(_skid_aura)


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_skid_wall_bounce_cd = maxf(0.0, _skid_wall_bounce_cd - delta)
	stun_timer = maxf(0.0, stun_timer - delta)
	if soot_face_timer > 0.0:
		soot_face_timer = maxf(0.0, soot_face_timer - delta)
		_soot_puff_cd -= delta
		if _soot_puff_cd <= 0.0 and _arena_ctrl != null and _arena_ctrl.has_method("_spawn_soot_cloud_vfx"):
			_soot_puff_cd = 0.48
			_arena_ctrl.call("_spawn_soot_cloud_vfx", get_hit_center() + Vector3(_facing * 0.65, 1.35, 0.2))

	if state == BossState.DEFEATED:
		velocity = velocity.move_toward(Vector3.ZERO, 16.0 * delta)
		global_position.y = maxf(ARENA_MIN_Y, global_position.y - 16.0 * delta)
		_refresh_visual_state(delta)
		return

	if _player_ref != null and is_instance_valid(_player_ref) and state in [
		BossState.PATROL,
		BossState.CALIPER_JAB_TELEGRAPH,
		BossState.PRESSURE_LOB_TELEGRAPH,
		BossState.PISTON_DASH_TELEGRAPH,
	]:
		var dx: float = _player_ref.global_position.x - global_position.x
		if absf(dx) > 0.35:
			_facing = 1.0 if dx > 0.0 else -1.0

	match state:
		BossState.PATROL:
			_tick_patrol(delta)
		BossState.CALIPER_JAB_TELEGRAPH:
			_tick_caliper_telegraph(delta)
		BossState.CALIPER_JAB_ACTIVE:
			_tick_caliper_active(delta)
		BossState.PRESSURE_LOB_TELEGRAPH:
			_tick_lob_telegraph(delta)
		BossState.PRESSURE_LOB_FIRE:
			_tick_lob_fire(delta)
		BossState.SEED_SEAM_PRESSURE:
			_tick_seed_seam_pressure(delta)
		BossState.LISTEN_LUMP:
			_tick_listen_lump(delta)
		BossState.PECK_LUMP:
			_tick_peck_lump(delta)
		BossState.PISTON_DASH_TELEGRAPH:
			_tick_piston_telegraph(delta)
		BossState.PISTON_DASH_ACTIVE:
			_tick_piston_active(delta)
		BossState.OVERHEAD_HOP_UP:
			_tick_overhead_hop_up(delta)
		BossState.OVERHEAD_AIM:
			_tick_overhead_aim(delta)
		BossState.OVERHEAD_DROP:
			_tick_overhead_drop(delta)
		BossState.STETHOSCOPE_SCAN_SWEEP:
			_tick_stethoscope_scan_sweep(delta)
		BossState.STEAM_GEYSER_RING:
			_tick_steam_geyser_ring(delta)
		BossState.CATWALK_STALK_SNIPE:
			_tick_catwalk_stalk_snipe(delta)
		BossState.TRIPLE_LEG_DRUMMING:
			_tick_triple_leg_drumming(delta)
		BossState.SKIDDING:
			_tick_skidding(delta)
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
		if dist < 4.2:
			desired_dir = -_facing * 0.65
		elif dist > 9.0:
			desired_dir = _facing
		else:
			desired_dir = _facing * 0.35
	velocity.x = move_toward(velocity.x, desired_dir * spd, 20.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_choose_next_move()


func _choose_next_move() -> void:
	# 场上真漏口几乎耗尽时，主动补埋防止空场拖节奏
	if _arena_ctrl != null and _arena_ctrl.has_method("get_active_real_lump_count"):
		if int(_arena_ctrl.call("get_active_real_lump_count")) <= 1:
			_enter_state(BossState.SEED_SEAM_PRESSURE, 0.72)
			return

	var cycle: Array[StringName] = MOVE_CYCLE_P2 if phase == 2 else MOVE_CYCLE_P1
	var move_name: StringName = cycle[_move_idx % cycle.size()]
	_move_idx += 1

	match move_name:
		&"STETHOSCOPE_SCAN_SWEEP":
			start_stethoscope_scan_sweep()
		&"STEAM_GEYSER_RING":
			start_steam_geyser_ring()
		&"CATWALK_STALK_SNIPE":
			start_catwalk_stalk_snipe()
		&"TRIPLE_LEG_DRUMMING":
			start_triple_leg_drumming()
		&"CALIPER_JAB":
			attack_weight = &"light"
			is_telegraphing = true
			is_parryable = true
			_charge_dir = _facing
			_enter_state(BossState.CALIPER_JAB_TELEGRAPH, CALIPER_TELEGRAPH_P2 if phase == 2 else CALIPER_TELEGRAPH_P1)
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
		&"PRESSURE_LOB":
			_enter_state(BossState.PRESSURE_LOB_TELEGRAPH, 0.50)
			is_telegraphing = true
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
		&"SEED_SEAM_PRESSURE":
			_enter_state(BossState.SEED_SEAM_PRESSURE, 0.72)
		&"LISTEN_AND_PECK":
			if _begin_listen_nearest_lump():
				return
			start_triple_leg_drumming()
		&"PISTON_DASH":
			start_piston_dash()
		&"OVERHEAD_DROP":
			_enter_state(BossState.OVERHEAD_HOP_UP, 0.65)
			velocity.y = 19.5
			if _player_ref != null and is_instance_valid(_player_ref):
				_overhead_target_x = clampf(_player_ref.global_position.x, -6.2, 6.2)
			else:
				_overhead_target_x = 0.0
			boss_feedback.emit("铁鹭跳上钢栅廊道！留意垂直落点预告！", Color(1.0, 0.74, 0.28))
			if audio_chime != null:
				audio_chime.play_bounce_boing()


func start_piston_dash() -> void:
	attack_weight = &"heavy"
	is_telegraphing = true
	is_parryable = true
	if _player_ref != null and is_instance_valid(_player_ref):
		_charge_dir = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
	else:
		_charge_dir = _facing
	_facing = _charge_dir
	_enter_state(BossState.PISTON_DASH_TELEGRAPH, PISTON_TELEGRAPH_P2 if phase == 2 else PISTON_TELEGRAPH_P1)
	boss_feedback.emit("D-83 红激光锁定！看准 [B+LB] 滑撞橙墙炸整条蒸汽管！", Color(1.0, 0.42, 0.26))
	if audio_chime != null:
		audio_chime.play_brass_band_snap()


## 专属花样 1：听诊声波扇扫（扫到 Y 预热实包会当场引爆！）
func start_stethoscope_scan_sweep() -> void:
	_sweep_phase = 0
	_sweep_progress = 0.0
	_sweep_hit_lumps.clear()
	last_sweep_ignited_lumps = 0
	if _player_ref != null and is_instance_valid(_player_ref):
		_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
	_sweep_start_x = clampf(global_position.x + _facing * 2.0, -13.0, 13.0)
	_sweep_end_x = clampf(global_position.x + _facing * 14.0, -13.5, 13.5)
	if absf(_sweep_end_x - _sweep_start_x) < 6.0:
		_facing = -_facing
		_sweep_start_x = clampf(global_position.x + _facing * 2.0, -13.0, 13.0)
		_sweep_end_x = clampf(global_position.x + _facing * 14.0, -13.5, 13.5)
	_sweep_current_x = _sweep_start_x
	_enter_state(BossState.STETHOSCOPE_SCAN_SWEEP, 0.60)
	boss_feedback.emit("铁鹭倾斜听诊盘扫声波！跳躲青圈 · 预热漏口会被扫爆！", Color(0.38, 0.96, 1.0))
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()


## 专属花样 2：引爆泄压喷泉（错拍 1-2-3 垂直蒸汽喷柱，D-87 不可弹反！）
func start_steam_geyser_ring() -> void:
	_geyser_spawned = false
	last_geyser_wave_count = 0
	velocity.x = 0.0
	_enter_state(BossState.STEAM_GEYSER_RING, 2.35)
	boss_feedback.emit("铁鹭加压管路！1-2-3 竖直蒸汽喷泉即将爆发，走位穿缝！", Color(1.0, 0.68, 0.24))
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()


## 专属花样 3：钢栅高台俯瞰狙击（跳上 y=5.0m，错拍抛可吞蒸汽罐，最后俯冲砸鼓包！）
func start_catwalk_stalk_snipe() -> void:
	_snipe_subphase = &"leap"
	_snipe_shots_left = 3 if phase == 2 else 2
	_snipe_shot_cd = 0.35
	last_snipe_shots_fired = 0
	last_snipe_did_aim = false
	_catwalk_hatch_fired = false
	_overhead_target_x = clampf(global_position.x * 0.4, -5.5, 5.5)
	_snipe_stalk_dir = 1.0 if _overhead_target_x < 0.0 else -1.0
	velocity = Vector3(0.0, 19.5, 0.0)
	_enter_state(BossState.CATWALK_STALK_SNIPE, 0.72)
	boss_feedback.emit("铁鹭跃上高台俯瞰狙击！用 [LB] 吞下抛出的蒸汽罐反轰！", Color(1.0, 0.80, 0.28))
	if audio_chime != null:
		audio_chime.play_bounce_boing()


## 专属花样 4：三足连踏震响（三拍滑稽踏步发不可弹反贴地涟漪 + 震醒附近鼓包！）
func start_triple_leg_drumming() -> void:
	_drum_beat_idx = 0
	_drum_beat_timer = 0.28
	_drum_active_leg = -1
	last_drum_beats_done = 0
	velocity.x = 0.0
	_enter_state(BossState.TRIPLE_LEG_DRUMMING, 1.85)
	boss_feedback.emit("三足连踏震响！跳躲贴地涟漪，附近鼓包会被震醒！", Color(0.98, 0.62, 0.26))
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()


func _begin_listen_nearest_lump() -> bool:
	if _arena_ctrl == null or not _arena_ctrl.has_method("pick_lump_for_heron_listen"):
		return false
	var info: Dictionary = _arena_ctrl.call("pick_lump_for_heron_listen", global_position.x) as Dictionary
	if info.is_empty():
		return false
	_target_lump_id = int(info.get("id", -1))
	_target_lump_x = float(info.get("x", 0.0))
	_facing = 1.0 if _target_lump_x >= global_position.x else -1.0
	_enter_state(BossState.LISTEN_LUMP, 1.15)
	boss_feedback.emit("铁鹭伏头测听漏口！快按 Y 预热金圈骗它自爆！", Color(1.0, 0.86, 0.34))
	return true


func _tick_stethoscope_scan_sweep(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	if _sweep_phase == 0:
		_state_timer -= delta
		if _state_timer <= 0.0:
			_sweep_phase = 1
			_sweep_progress = 0.0
			_state_timer = 1.25
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
		return

	_state_timer -= delta
	_sweep_progress = clampf(1.0 - _state_timer / 1.25, 0.0, 1.0)
	_sweep_current_x = lerpf(_sweep_start_x, _sweep_end_x, _sweep_progress)

	# 双向危险：声波扫过任何 Y 预热实包时立刻将其引爆为 6.2m 蒸汽柱！
	if _arena_ctrl != null and _arena_ctrl.has_method("on_heron_scan_cross_x"):
		var ignited: int = int(_arena_ctrl.call("on_heron_scan_cross_x", _sweep_current_x, _sweep_hit_lumps))
		if ignited > 0:
			last_sweep_ignited_lumps += ignited
			if state != BossState.STETHOSCOPE_SCAN_SWEEP:
				return

	# 若玩家站在低处被声波扇束正面扫过则轻伤提示（跳过或绕背即可躲开！）
	if _player_ref != null and is_instance_valid(_player_ref):
		if absf(_player_ref.global_position.x - _sweep_current_x) <= 0.92 and _player_ref.global_position.y <= 1.15:
			if _player_ref.has_method("take_damage"):
				var push_dir: float = 1.0 if _sweep_end_x >= _sweep_start_x else -1.0
				_player_ref.call("take_damage", 1, Vector3(push_dir, 0.55, 0.0), &"sonic_sweep")

	if _state_timer <= 0.0:
		completed_moves.append(&"STETHOSCOPE_SCAN_SWEEP")
		_enter_state(BossState.PATROL, 1.15 if phase == 2 else 1.45)


func _tick_steam_geyser_ring(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	if not _geyser_spawned and _state_timer <= 2.15:
		_geyser_spawned = true
		camera_shake_requested.emit(0.28, 0.16)
		var base_x: float = 0.0
		if _player_ref != null and is_instance_valid(_player_ref):
			base_x = clampf(_player_ref.global_position.x, -9.0, 9.0)
		var positions: Array[float] = [
			clampf(base_x - 4.4, -13.2, 13.2),
			clampf(base_x, -13.2, 13.2),
			clampf(base_x + 4.4, -13.2, 13.2),
		]
		var parent_node: Node = get_parent()
		if parent_node != null:
			for k in range(positions.size()):
				var geyser := UnparryableDeckHazard.new()
				geyser.name = "HeronSteamGeyser_%d" % k
				parent_node.add_child(geyser)
				geyser.setup_geyser(positions[k], 0.55 + float(k) * 0.34, self, _arena_ctrl, k + 1, _popup_font)
				last_geyser_wave_count += 1
		if audio_chime != null:
			audio_chime.play_iron_clang()
	_state_timer -= delta
	if _state_timer <= 0.0:
		completed_moves.append(&"STEAM_GEYSER_RING")
		_enter_state(BossState.PATROL, 1.25 if phase == 2 else 1.55)


func _tick_catwalk_stalk_snipe(delta: float) -> void:
	if _snipe_subphase == &"leap":
		var dx: float = _overhead_target_x - global_position.x
		velocity.x = clampf(dx * 4.0, -11.5, 11.5)
		_state_timer -= delta
		if (global_position.y >= CATWALK_Y and velocity.y <= 1.2) or _state_timer <= 0.0:
			global_position.y = CATWALK_Y
			velocity = Vector3.ZERO
			_snipe_subphase = &"stalk"
			_state_timer = 1.95 if phase == 2 else 1.65
			_snipe_shot_cd = 0.25
		return

	if _snipe_subphase == &"stalk":
		global_position.y = CATWALK_Y
		# 在钢栅高台上优雅巡视摇晃琥珀单眼
		global_position.x += _snipe_stalk_dir * 4.4 * delta
		if global_position.x > 5.8:
			_snipe_stalk_dir = -1.0
		elif global_position.x < -5.8:
			_snipe_stalk_dir = 1.0
		if _player_ref != null and is_instance_valid(_player_ref):
			_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
		velocity = Vector3.ZERO

		_snipe_shot_cd -= delta
		if _snipe_shots_left > 0 and _snipe_shot_cd <= 0.0:
			_spawn_arcing_steam_canister()
			_snipe_shots_left -= 1
			last_snipe_shots_fired += 1
			_snipe_shot_cd = 0.44

		_state_timer -= delta
		if _state_timer <= 0.0:
			_snipe_subphase = &"dive_aim"
			last_snipe_did_aim = true
			_snipe_dive_x = global_position.x
			if _arena_ctrl != null and _arena_ctrl.has_method("pick_lump_for_heron_listen"):
				var linfo: Dictionary = _arena_ctrl.call("pick_lump_for_heron_listen", global_position.x) as Dictionary
				if not linfo.is_empty():
					_snipe_dive_x = clampf(float(linfo["x"]), -9.2, 9.2)
			elif _player_ref != null and is_instance_valid(_player_ref):
				_snipe_dive_x = clampf(_player_ref.global_position.x, -9.2, 9.2)
			_catwalk_hatch_fired = false
			_state_timer = 0.38
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
		return

	if _snipe_subphase == &"dive_aim":
		global_position.y = CATWALK_Y
		global_position.x = move_toward(global_position.x, _snipe_dive_x, 8.5 * delta)
		velocity = Vector3.ZERO
		_state_timer -= delta
		if _state_timer <= 0.0:
			_snipe_subphase = &"dive"
			velocity = Vector3(clampf((_snipe_dive_x - global_position.x) * 3.0, -9.0, 9.0), -18.5, 0.0)
			_state_timer = 0.90
		return

	# dive（重力由 _apply_arena_motion 统一结算，杜绝双倍加速度闪现！）
	_state_timer -= delta
	if global_position.y <= ARENA_MIN_Y + 0.05 or _state_timer <= 0.0:
		global_position.y = ARENA_MIN_Y
		velocity = Vector3.ZERO
		camera_shake_requested.emit(0.32, 0.20)
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()
		if _arena_ctrl != null and _arena_ctrl.has_method("on_heron_overhead_slam"):
			_arena_ctrl.call("on_heron_overhead_slam", global_position.x)
		completed_moves.append(&"CATWALK_STALK_SNIPE")
		if state == BossState.CATWALK_STALK_SNIPE:
			_enter_state(BossState.PATROL, 1.15 if phase == 2 else 1.45)


func _spawn_arcing_steam_canister() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := ArcingSteamCanister.new()
	proj.name = "ArcingSteamCanister"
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
	var m := CylinderMesh.new()
	m.top_radius = 0.26
	m.bottom_radius = 0.26
	m.height = 0.62
	orb.mesh = m
	orb.rotation.z = deg_to_rad(90.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.86, 0.34)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.18)
	mat.emission_energy_multiplier = 2.6
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	# 亮青箍环强化“可 LB 吞弹”识别
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.32
	tm.outer_radius = 0.42
	ring.mesh = tm
	ring.rotation.x = deg_to_rad(90.0)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.36, 0.98, 1.0)
	rmat.emission_enabled = true
	rmat.emission = Color(0.30, 0.94, 1.0)
	rmat.emission_energy_multiplier = 2.2
	ring.set_surface_override_material(0, rmat)
	proj.add_child(ring)

	parent_node.add_child(proj)
	var spawn_pos := Vector3(global_position.x + _facing * 0.95, global_position.y + 2.4, 0.0)
	proj.global_position = spawn_pos

	var target_x: float = spawn_pos.x + _facing * 6.5
	if _player_ref != null and is_instance_valid(_player_ref):
		target_x = _player_ref.global_position.x
	var flight_t: float = 0.85
	var vx: float = clampf((target_x - spawn_pos.x) / flight_t, -13.0, 13.0)
	var vy: float = (0.7 - spawn_pos.y + 0.5 * proj.gravity_accel * flight_t * flight_t) / flight_t
	proj.velocity = Vector3(vx, clampf(vy, 1.5, 9.5), 0.0)
	if audio_chime != null:
		audio_chime.play_cannon_fire()


func _tick_triple_leg_drumming(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	_drum_beat_timer -= delta
	if _drum_beat_idx < 3 and _drum_beat_timer <= 0.0:
		_drum_active_leg = _drum_beat_idx
		_drum_beat_idx += 1
		last_drum_beats_done = _drum_beat_idx
		_drum_beat_timer = 0.44
		camera_shake_requested.emit(0.18 + float(_drum_beat_idx) * 0.06, 0.14)
		_spawn_boss_popup("踏 %d!" % _drum_beat_idx, Color(1.0, 0.72, 0.24))
		if audio_chime != null:
			audio_chime.play_iron_clang()

		# D-87：不可弹反贴地涟漪（必须跳躲！）
		var parent_node: Node = get_parent()
		if parent_node != null:
			if _drum_beat_idx < 3:
				var r_dir: float = _facing if _drum_beat_idx == 1 else -_facing
				var rip := UnparryableDeckHazard.new()
				rip.name = "DrumRipple_%d" % _drum_beat_idx
				parent_node.add_child(rip)
				rip.setup_ripple(Vector3(global_position.x + r_dir * 0.6, 0.0, 0.0), r_dir, 9.5, self)
			else:
				# 第 3 拍后足猛踏：双方向低涟漪 + 震醒附近鼓包！
				for d in [-1.0, 1.0]:
					var rip2 := UnparryableDeckHazard.new()
					rip2.name = "DrumRipple_Twin"
					parent_node.add_child(rip2)
					rip2.setup_ripple(Vector3(global_position.x + d * 0.8, 0.0, 0.0), d, 10.5, self)

		if _arena_ctrl != null and _arena_ctrl.has_method("on_heron_drum_shift_lumps"):
			_arena_ctrl.call("on_heron_drum_shift_lumps", global_position.x, _drum_beat_idx)

	_state_timer -= delta
	if _state_timer <= 0.0:
		_drum_active_leg = -1
		completed_moves.append(&"TRIPLE_LEG_DRUMMING")
		_enter_state(BossState.PATROL, 1.15 if phase == 2 else 1.45)


func _tick_caliper_telegraph(delta: float) -> void:
	velocity.x = move_toward(velocity.x, -_charge_dir * 1.4, 16.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.CALIPER_JAB_ACTIVE, 0.34)
		velocity.x = _charge_dir * CALIPER_JAB_SPEED


func _tick_caliper_active(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		is_telegraphing = false
		is_parryable = false
		_enter_state(BossState.PATROL, 1.25 if phase == 2 else 1.55)


func _tick_lob_telegraph(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_lob_shots_left = 2 if phase == 2 else 1
		_lob_shot_cd = 0.0
		_enter_state(BossState.PRESSURE_LOB_FIRE, 0.82)


func _tick_lob_fire(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
	_lob_shot_cd -= delta
	if _lob_shots_left > 0 and _lob_shot_cd <= 0.0:
		_spawn_pressure_rivet()
		_lob_shots_left -= 1
		_lob_shot_cd = 0.32
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.PATROL, 1.25 if phase == 2 else 1.65)


func _spawn_pressure_rivet() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := EnemyProjectile.new()
	proj.name = "PressureRivetShot"
	proj.owner_enemy = self
	proj.can_swallow = true
	proj.hit_source = &"swallow_shot"

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.38
	col.shape = sph
	proj.add_child(col)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var m := SphereMesh.new()
	m.radius = 0.36
	m.height = 0.72
	orb.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.56, 0.18)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.52, 0.14)
	mat.emission_energy_multiplier = 2.2
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.32
	tm.outer_radius = 0.40
	ring.mesh = tm
	ring.rotation.x = deg_to_rad(90.0)
	ring.set_surface_override_material(0, _brass_mat)
	proj.add_child(ring)

	parent_node.add_child(proj)
	var aim_x: float = _facing
	if _player_ref != null and is_instance_valid(_player_ref):
		aim_x = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
	proj.global_position = Vector3(global_position.x + aim_x * 1.15, maxf(1.05, global_position.y + 1.10), 0.0)
	proj.velocity = Vector3(aim_x * (RIVET_SPEED + (1.4 if phase == 2 else 0.0)), 0.0, 0.0)
	if audio_chime != null:
		audio_chime.play_bounce_boing()


func _tick_seed_seam_pressure(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		if _arena_ctrl != null and _arena_ctrl.has_method("replenish_real_lumps_if_low"):
			var seeded: int = int(_arena_ctrl.call("replenish_real_lumps_if_low"))
			if seeded > 0:
				_spawn_boss_popup("补埋鼓包 ×%d" % seeded, Color(0.98, 0.80, 0.34))
				if audio_chime != null:
					audio_chime.play_beetle_steam_chug()
		_enter_state(BossState.PATROL, 1.15 if phase == 2 else 1.45)


func _tick_listen_lump(delta: float) -> void:
	var dx: float = _target_lump_x - global_position.x
	if absf(dx) > 1.45:
		_facing = 1.0 if dx > 0.0 else -1.0
		velocity.x = move_toward(velocity.x, _facing * 6.8, 22.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.PECK_LUMP, 0.34)
		velocity.x = 0.0
		if _arena_ctrl != null and _arena_ctrl.has_method("on_heron_peck_lump"):
			_arena_ctrl.call("on_heron_peck_lump", _target_lump_id)


func _tick_peck_lump(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		if state == BossState.PECK_LUMP:
			_enter_state(BossState.PATROL, 1.25 if phase == 2 else 1.55)


func _tick_piston_telegraph(delta: float) -> void:
	if _state_timer > 0.25 and _player_ref != null and is_instance_valid(_player_ref):
		var dx: float = _player_ref.global_position.x - global_position.x
		if absf(dx) > 0.25:
			_charge_dir = 1.0 if dx > 0.0 else -1.0
			_facing = _charge_dir
	velocity.x = move_toward(velocity.x, -_charge_dir * 1.8, 18.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.PISTON_DASH_ACTIVE, 0.96)
		var spd: float = PISTON_DASH_SPEED_P2 if phase == 2 else PISTON_DASH_SPEED_P1
		velocity = Vector3(_charge_dir * spd, 0.0, 0.0)


func _tick_piston_active(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0 or global_position.x <= ARENA_MIN_X + 0.25 or global_position.x >= ARENA_MAX_X - 0.25:
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"
		velocity.x *= 0.22
		_enter_state(BossState.PATROL, 1.35 if phase == 2 else 1.70)


func _tick_overhead_hop_up(delta: float) -> void:
	var dx: float = _overhead_target_x - global_position.x
	velocity.x = clampf(dx * 3.8, -11.5, 11.5)
	_state_timer -= delta
	if global_position.y >= CATWALK_Y and velocity.y <= 1.0:
		global_position.y = CATWALK_Y
		velocity = Vector3.ZERO
		_enter_state(BossState.OVERHEAD_AIM, 0.72)
	elif _state_timer <= 0.0 and global_position.y < CATWALK_Y:
		global_position.y = CATWALK_Y
		velocity = Vector3.ZERO
		_enter_state(BossState.OVERHEAD_AIM, 0.72)


func _tick_overhead_aim(delta: float) -> void:
	if _state_timer > 0.22 and _player_ref != null and is_instance_valid(_player_ref):
		_overhead_target_x = clampf(_player_ref.global_position.x, -6.2, 6.2)
	global_position.x = move_toward(global_position.x, _overhead_target_x, 7.5 * delta)
	global_position.y = CATWALK_Y
	velocity = Vector3.ZERO
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.OVERHEAD_DROP, 0.90)
		velocity = Vector3(0.0, -24.0, 0.0)


func _tick_overhead_drop(delta: float) -> void:
	# 重力由 _apply_arena_motion 统一结算，杜绝双倍下坠加速度
	_state_timer -= delta
	if global_position.y <= ARENA_MIN_Y + 0.05 or _state_timer <= 0.0:
		global_position.y = ARENA_MIN_Y
		velocity = Vector3.ZERO
		camera_shake_requested.emit(0.32, 0.22)
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()
		if _arena_ctrl != null and _arena_ctrl.has_method("on_heron_overhead_slam"):
			_arena_ctrl.call("on_heron_overhead_slam", global_position.x)
		if state == BossState.OVERHEAD_DROP:
			_enter_state(BossState.PATROL, 1.35)


func _tick_skidding(delta: float) -> void:
	_skid_timer -= delta
	var min_spd: float = 16.5
	if absf(velocity.x) < min_spd:
		var dir_x: float = 1.0 if velocity.x >= 0.0 else -1.0
		velocity.x = dir_x * min_spd
	if _skid_timer <= 0.0:
		player_launched = false
		is_flung = false
		if _skid_pipe_damage_dealt == 0:
			boss_feedback.emit("打滑结束！先按 Y 照管子预热，再 B+LB 撞橙墙链爆（8~18 HP）！", Color(0.95, 0.84, 0.42))
		_enter_state(BossState.STUNNED, 1.15)


func _tick_stunned(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		player_launched = false
		is_flung = false
		_enter_state(BossState.PATROL, 1.05)


func _tick_vacuum_alarm(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.PATROL, 1.10)


func _apply_arena_motion(delta: float) -> void:
	_prev_pos_y = global_position.y
	var on_catwalk_hold: bool = (state == BossState.OVERHEAD_AIM) or (state == BossState.CATWALK_STALK_SNIPE and (_snipe_subphase == &"stalk" or _snipe_subphase == &"dive_aim"))
	if not on_catwalk_hold:
		if gravity_scale > 0.05:
			if global_position.y > ARENA_MIN_Y:
				velocity.y -= NORMAL_GRAVITY * gravity_scale * delta
			elif velocity.y < 0.0:
				velocity.y = 0.0
		elif state in [BossState.PATROL, BossState.STUNNED, BossState.LISTEN_LUMP, BossState.PECK_LUMP, BossState.STEAM_GEYSER_RING, BossState.TRIPLE_LEG_DRUMMING, BossState.VACUUM_ALARM]:
			# 0.0g 舱室稳态阻尼：受击弹起后不至于永久死贴天花板
			var return_vy: float = -3.2 if (state == BossState.PATROL and global_position.y > 1.2) else 0.0
			velocity.y = move_toward(velocity.y, return_vy, 12.0 * delta)

	global_position += velocity * delta
	global_position.z = 0.0

	# 从 y=5.0m 钢栅廊道穿落时触发钢格板活门开合闪光（避免穿模感）
	if not _catwalk_hatch_fired and _prev_pos_y >= CATWALK_Y - 0.1 and global_position.y < CATWALK_Y - 0.15 and absf(global_position.x) <= 7.1:
		if state == BossState.OVERHEAD_DROP or (state == BossState.CATWALK_STALK_SNIPE and _snipe_subphase == &"dive"):
			_catwalk_hatch_fired = true
			if _arena_ctrl != null and _arena_ctrl.has_method("on_heron_cross_catwalk"):
				_arena_ctrl.call("on_heron_cross_catwalk", global_position.x)

	if global_position.x <= ARENA_MIN_X:
		global_position.x = ARENA_MIN_X
		if state == BossState.SKIDDING:
			_handle_skid_orange_bounce(1.0)
		else:
			velocity.x = maxf(0.0, velocity.x)
	elif global_position.x >= ARENA_MAX_X:
		global_position.x = ARENA_MAX_X
		if state == BossState.SKIDDING:
			_handle_skid_orange_bounce(-1.0)
		else:
			velocity.x = minf(0.0, velocity.x)

	if global_position.y < ARENA_MIN_Y:
		global_position.y = ARENA_MIN_Y
		velocity.y = maxf(0.0, velocity.y)
	elif global_position.y > ARENA_MAX_Y:
		global_position.y = ARENA_MAX_Y
		velocity.y = minf(0.0, velocity.y)


func _handle_skid_orange_bounce(normal_x: float) -> void:
	if _skid_wall_bounce_cd > 0.0:
		velocity.x = normal_x * absf(velocity.x)
		return
	_skid_wall_bounce_cd = 0.14
	_skid_wall_bounces += 1
	velocity.x = normal_x * SKID_LAUNCH_SPEED
	_facing = normal_x
	if _arena_ctrl != null and _arena_ctrl.has_method("trigger_orange_wall_bounce_fx"):
		_arena_ctrl.call("trigger_orange_wall_bounce_fx", normal_x)
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	camera_shake_requested.emit(0.32, 0.18)
	_spawn_boss_popup("橙垫反弹!", Color(1.0, 0.62, 0.18))
	if _skid_wall_bounces >= 2:
		_skid_timer = minf(_skid_timer, 0.45)


func _enter_state(next_state: BossState, duration: float) -> void:
	state = next_state
	_state_timer = duration
	if next_state == BossState.STUNNED:
		stun_timer = duration
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"
	elif next_state == BossState.SKIDDING:
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"
		player_launched = true
		is_flung = true
		_skid_timer = duration
		_skid_wall_bounces = 0
		_skid_pipe_damage_dealt = 0
		_skid_wall_bounce_cd = 0.0
	elif next_state == BossState.VACUUM_ALARM:
		is_telegraphing = false
		is_parryable = false
		player_launched = false
		is_flung = false
		attack_weight = &"light"
	elif next_state == BossState.OVERHEAD_DROP:
		_catwalk_hatch_fired = false
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"
	elif next_state not in [
		BossState.CALIPER_JAB_TELEGRAPH,
		BossState.CALIPER_JAB_ACTIVE,
		BossState.PISTON_DASH_TELEGRAPH,
		BossState.PISTON_DASH_ACTIVE,
	]:
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"


func on_heavy_parried(player_pos: Vector3, aim_dir: Vector3 = Vector3.RIGHT) -> void:
	if is_defeated or permanently_defeated:
		return
	# 轻啄锤喙只走普通弹反晕 1.1s，把重钟滑撞留给 D-83 红激光活塞重冲
	if state == BossState.CALIPER_JAB_TELEGRAPH or state == BossState.CALIPER_JAB_ACTIVE:
		on_parried(player_pos, &"light")
		boss_feedback.emit("轻啄只需单按 [LB] 即可弹反（[B+LB] 重滑留给红激光重冲！）", Color(0.55, 0.96, 1.0))
		return
	var dir_x: float = signf(aim_dir.x)
	if absf(dir_x) < 0.1:
		dir_x = 1.0 if global_position.x >= player_pos.x else -1.0
	if _arena_ctrl != null and _arena_ctrl.has_method("get_preferred_skid_dir"):
		dir_x = float(_arena_ctrl.call("get_preferred_skid_dir", global_position.x, dir_x))
	velocity = Vector3(dir_x * SKID_LAUNCH_SPEED, 0.0, 0.0)
	_facing = dir_x
	if _arena_ctrl != null and _arena_ctrl.has_method("on_boss_skid_started"):
		_arena_ctrl.call("on_boss_skid_started")
	_enter_state(BossState.SKIDDING, SKID_MAX_DURATION)
	skid_started.emit(velocity)
	_spawn_boss_popup("失衡打滑!", Color(1.0, 0.88, 0.28))
	boss_feedback.emit("B+LB 重钟震滑！铁鹭撞向橙色反弹墙扫爆预热蒸汽管！", Color(1.0, 0.86, 0.26))
	camera_shake_requested.emit(0.42, 0.24)
	hitstop_requested.emit(0.06)


func on_parried(player_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if is_defeated or permanently_defeated:
		return
	if parry_tier == &"heavy" and (state == BossState.PISTON_DASH_TELEGRAPH or state == BossState.PISTON_DASH_ACTIVE):
		on_heavy_parried(player_pos, Vector3(1.0 if global_position.x >= player_pos.x else -1.0, 0.0, 0.0))
		return
	velocity = Vector3.ZERO
	_enter_state(BossState.STUNNED, 1.10)
	_spawn_boss_popup("弹反晕 1.1s!", Color(0.55, 0.96, 1.0))
	boss_feedback.emit("轻 LB 弹反锤喙成功！铁鹭眩晕 1.1s！", Color(0.52, 0.95, 1.0))


func on_pipe_chain_blast(chain_count: int, total_dmg: int, blast_origin: Vector3, keep_skidding: bool = false) -> void:
	if is_defeated or permanently_defeated:
		return
	if not keep_skidding:
		var away_x: float = 1.0 if global_position.x >= blast_origin.x else -1.0
		velocity = Vector3(away_x * 6.0, 9.2, 0.0)
		player_launched = false
		is_flung = false
		if state != BossState.VACUUM_ALARM and state != BossState.DEFEATED:
			_enter_state(BossState.STUNNED, 1.35)
	_spawn_boss_popup("管爆 ×%d! -%d" % [chain_count, total_dmg], Color(1.0, 0.44, 0.16))
	camera_shake_requested.emit(minf(0.66, 0.30 + 0.09 * float(chain_count)), 0.28)
	hitstop_requested.emit(0.06)


func apply_stun(duration: float, knock_dir: Vector3) -> void:
	if is_defeated or permanently_defeated or state == BossState.VACUUM_ALARM or state == BossState.SKIDDING:
		return
	velocity.x = signf(knock_dir.x) * 4.2 if absf(knock_dir.x) > 0.05 else velocity.x
	_enter_state(BossState.STUNNED, maxf(stun_timer, duration))


func apply_damage_with_phase_lock(amount: int, _source: StringName = &"") -> int:
	if amount <= 0 or is_defeated or permanently_defeated or state == BossState.VACUUM_ALARM:
		return 0
	_hurt_flash_timer = 0.14
	var old_hp: int = hp
	if phase == 1 and hp - amount <= PHASE_2_THRESHOLD:
		hp = PHASE_2_THRESHOLD
		phase = 2
		var locked_dealt: int = old_hp - hp
		_enter_state(BossState.VACUUM_ALARM, 1.20)
		hp_changed.emit(hp, max_hp, phase)
		phase_changed.emit(phase)
		vacuum_alarm_triggered.emit()
		_spawn_boss_popup("P2 真空抽气!", Color(0.42, 0.94, 1.0))
		boss_feedback.emit("P2 舱底抽成 1.0g 真空！开伞零升力 · 钢栅与立柱可骨传导 Y 声呐！（硬锁 44 HP）", Color(0.44, 0.92, 1.0))
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()
		return locked_dealt

	hp = maxi(0, hp - amount)
	var dealt: int = old_hp - hp
	hp_changed.emit(hp, max_hp, phase)
	if hp <= 0:
		_enter_defeated()
	return dealt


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
		final_dmg = 5
		_hit_cooldown = 0.10
		if state != BossState.SKIDDING:
			_enter_state(BossState.STUNNED, 0.85)
	elif hit_source == &"iron_ball" or hit_source == &"iron_jet":
		final_dmg = 3
		_hit_cooldown = 0.28
	else:
		_hit_cooldown = 0.12

	var dealt: int = apply_damage_with_phase_lock(final_dmg, hit_source)
	if dealt > 0:
		if state != BossState.SKIDDING and state != BossState.DEFEATED and state != BossState.VACUUM_ALARM:
			velocity.x += signf(hit_dir.x) * 2.0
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
	_spawn_boss_popup("绿灯鞠躬 · 检漏合格", Color(0.46, 0.98, 0.66))
	boss_feedback.emit("「潜压测漏鹭」点亮尾端绿灯低头鞠躬！（按 R 可重打）", Color(0.46, 0.98, 0.66))


func escape_reset() -> void:
	velocity = Vector3.ZERO
	global_position = _spawn_pos
	player_launched = false
	is_flung = false
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	_drum_active_leg = -1
	_sweep_hit_lumps.clear()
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
	_enter_state(BossState.PATROL, 1.25)
	hp_changed.emit(hp, max_hp, phase)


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
	_skid_pipe_damage_dealt = 0
	_skid_wall_bounces = 0
	_move_idx = 0
	_drum_active_leg = -1
	_sweep_hit_lumps.clear()
	last_sweep_ignited_lumps = 0
	last_geyser_wave_count = 0
	last_snipe_shots_fired = 0
	last_snipe_did_aim = false
	last_drum_beats_done = 0
	soot_face_timer = 0.0
	_catwalk_hatch_fired = false
	completed_moves.clear()
	_enter_state(BossState.PATROL, 1.25)
	hp_changed.emit(hp, max_hp, phase)


func _refresh_visual_state(delta: float) -> void:
	if _model_root == null:
		return
	_model_root.scale.x = 1.0 if _facing >= 0.0 else -1.0

	if _brass_mat != null:
		if _hurt_flash_timer > 0.0:
			_brass_mat.albedo_color = Color(1.0, 0.96, 0.86)
			_brass_mat.emission_enabled = true
			_brass_mat.emission = Color(1.0, 0.90, 0.45)
			_brass_mat.emission_energy_multiplier = 1.8
		elif state == BossState.PISTON_DASH_TELEGRAPH or state == BossState.PISTON_DASH_ACTIVE:
			_brass_mat.albedo_color = Color(0.96, 0.34, 0.16)
			_brass_mat.emission_enabled = true
			_brass_mat.emission = Color(1.0, 0.28, 0.10)
			_brass_mat.emission_energy_multiplier = 1.2
		elif state == BossState.STETHOSCOPE_SCAN_SWEEP:
			_brass_mat.albedo_color = Color(0.76, 0.84, 0.88)
			_brass_mat.emission_enabled = true
			_brass_mat.emission = Color(0.24, 0.92, 1.0)
			_brass_mat.emission_energy_multiplier = 0.72
		elif state == BossState.STEAM_GEYSER_RING or state == BossState.TRIPLE_LEG_DRUMMING:
			_brass_mat.albedo_color = Color(0.96, 0.66, 0.24)
			_brass_mat.emission_enabled = true
			_brass_mat.emission = Color(1.0, 0.56, 0.16)
			_brass_mat.emission_energy_multiplier = 0.80
		elif state == BossState.CALIPER_JAB_TELEGRAPH or state == BossState.CALIPER_JAB_ACTIVE:
			_brass_mat.albedo_color = Color(0.98, 0.82, 0.26)
			_brass_mat.emission_enabled = true
			_brass_mat.emission = Color(1.0, 0.80, 0.22)
			_brass_mat.emission_energy_multiplier = 0.85
		elif state == BossState.DEFEATED:
			_brass_mat.albedo_color = Color(0.68, 0.64, 0.48)
			_brass_mat.emission_enabled = false
		else:
			_brass_mat.albedo_color = _base_brass_color
			_brass_mat.emission_enabled = false

	# 自爆后瓷盘头被熏黑的滑稽表情（2.2s 内渐渐恢复白净）
	if _dish_mat != null:
		if soot_face_timer > 0.0:
			var t_soot: float = clampf(soot_face_timer / 2.2, 0.0, 1.0)
			_dish_mat.albedo_color = _base_dish_color.lerp(Color(0.20, 0.21, 0.22), t_soot * 0.92)
		else:
			_dish_mat.albedo_color = _base_dish_color

	# 琥珀单眼在扇扫与高台狙击时高亮闪烁！
	if _dish_eye_mat != null:
		if state == BossState.STETHOSCOPE_SCAN_SWEEP:
			_dish_eye_mat.albedo_color = Color(0.42, 0.98, 1.0)
			_dish_eye_mat.emission = Color(0.28, 0.96, 1.0)
			_dish_eye_mat.emission_energy_multiplier = 4.2 + sin(_anim_time * 24.0) * 0.8
		elif state == BossState.CATWALK_STALK_SNIPE:
			_dish_eye_mat.albedo_color = Color(1.0, 0.84, 0.24)
			_dish_eye_mat.emission = Color(1.0, 0.68, 0.10)
			_dish_eye_mat.emission_energy_multiplier = 4.4 + sin(_anim_time * 18.0) * 1.0
		else:
			_dish_eye_mat.albedo_color = Color(1.0, 0.78, 0.22)
			_dish_eye_mat.emission = Color(1.0, 0.72, 0.16)
			_dish_eye_mat.emission_energy_multiplier = 2.4

	if _tail_lamp_mat != null and _tail_light != null:
		if state == BossState.DEFEATED:
			var g_col := Color(0.32, 0.96, 0.56)
			_tail_lamp_mat.albedo_color = g_col
			_tail_lamp_mat.emission = g_col
			_tail_lamp_mat.emission_energy_multiplier = 2.6 + 0.5 * sin(_anim_time * 2.4)
			_tail_light.light_color = g_col
			_tail_light.light_energy = 2.4
		elif state == BossState.PISTON_DASH_TELEGRAPH or state == BossState.PISTON_DASH_ACTIVE:
			var r_col := Color(1.0, 0.24, 0.16)
			_tail_lamp_mat.albedo_color = r_col
			_tail_lamp_mat.emission = r_col
			_tail_lamp_mat.emission_energy_multiplier = 3.8
			_tail_light.light_color = r_col
			_tail_light.light_energy = 3.0
		elif phase == 2:
			var p2_col := Color(0.42, 0.92, 1.0)
			_tail_lamp_mat.albedo_color = p2_col
			_tail_lamp_mat.emission = p2_col
			_tail_lamp_mat.emission_energy_multiplier = 2.8
			_tail_light.light_color = p2_col
			_tail_light.light_energy = 2.1
		else:
			var a_col := Color(1.0, 0.72, 0.22)
			_tail_lamp_mat.albedo_color = a_col
			_tail_lamp_mat.emission = a_col
			_tail_lamp_mat.emission_energy_multiplier = 2.5
			_tail_light.light_color = a_col
			_tail_light.light_energy = 1.9

	if _body_pivot != null and _neck_pivot != null and _head_pivot != null:
		var target_body_y: float = 1.72
		var target_body_rot: float = 0.0
		var target_neck_rot: float = 0.0
		var target_head_rot: float = 0.0
		match state:
			BossState.STETHOSCOPE_SCAN_SWEEP:
				target_body_y = 1.56
				target_body_rot = deg_to_rad(-16.0)
				target_neck_rot = deg_to_rad(-40.0 + _sweep_progress * 18.0)
				target_head_rot = deg_to_rad(-42.0 + _sweep_progress * 52.0)
			BossState.STEAM_GEYSER_RING:
				target_body_y = 1.28 + absf(sin(_anim_time * 14.0)) * 0.16
				target_body_rot = deg_to_rad(-8.0)
				target_neck_rot = deg_to_rad(14.0)
			BossState.CATWALK_STALK_SNIPE:
				if _snipe_subphase == &"stalk":
					target_body_y = 1.62
					target_neck_rot = deg_to_rad(-28.0)
					target_head_rot = deg_to_rad(-36.0 + sin(_anim_time * 6.5) * 18.0)
				elif _snipe_subphase == &"dive":
					target_body_y = 1.38
					target_body_rot = deg_to_rad(-34.0)
					target_neck_rot = deg_to_rad(-60.0)
			BossState.TRIPLE_LEG_DRUMMING:
				target_body_y = 1.68 + absf(sin(_drum_beat_timer * 14.0)) * 0.24
				target_body_rot = sin(_drum_beat_timer * 18.0) * 0.14
				target_neck_rot = deg_to_rad(18.0 + sin(_anim_time * 16.0) * 16.0)
				target_head_rot = deg_to_rad(-14.0 * float(_drum_beat_idx))
			BossState.LISTEN_LUMP:
				target_body_y = 1.38
				target_body_rot = deg_to_rad(-18.0)
				target_neck_rot = deg_to_rad(-54.0)
				target_head_rot = deg_to_rad(-28.0)
			BossState.PECK_LUMP:
				target_body_y = 1.24
				target_body_rot = deg_to_rad(-28.0)
				target_neck_rot = deg_to_rad(-76.0)
				target_head_rot = deg_to_rad(-18.0)
			BossState.PISTON_DASH_TELEGRAPH, BossState.PISTON_DASH_ACTIVE:
				target_body_y = 1.32
				target_body_rot = deg_to_rad(-12.0)
				target_neck_rot = deg_to_rad(-62.0)
				target_head_rot = deg_to_rad(18.0)
			BossState.CALIPER_JAB_TELEGRAPH:
				target_neck_rot = deg_to_rad(20.0)
			BossState.CALIPER_JAB_ACTIVE:
				target_neck_rot = deg_to_rad(-44.0)
			BossState.SKIDDING:
				target_body_y = 1.48
				target_body_rot = deg_to_rad(22.0)
				target_neck_rot = deg_to_rad(30.0)
			BossState.STUNNED:
				target_body_y = 1.42
				target_body_rot = deg_to_rad(10.0) + sin(_anim_time * 16.0) * 0.08
				target_neck_rot = deg_to_rad(18.0)
				if soot_face_timer > 0.0:
					target_head_rot = deg_to_rad(28.0) + sin(_anim_time * 24.0) * 0.22
			BossState.DEFEATED:
				target_body_y = 1.30
				target_body_rot = deg_to_rad(-26.0)
				target_neck_rot = deg_to_rad(-52.0)
				target_head_rot = deg_to_rad(-14.0)
			_:
				target_body_y = 1.72 + sin(_anim_time * 2.8) * 0.05
		_body_pivot.position.y = lerpf(_body_pivot.position.y, target_body_y, minf(1.0, delta * 10.0))
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, target_body_rot, minf(1.0, delta * 10.0))
		_neck_pivot.rotation.z = lerpf(_neck_pivot.rotation.z, target_neck_rot, minf(1.0, delta * 11.0))
		_head_pivot.rotation.z = lerpf(_head_pivot.rotation.z, target_head_rot, minf(1.0, delta * 12.0))

	# 三足细长铰接腿步态 / 滑稽三拍高抬连踏 / 失衡打滑劈叉
	var walk_amp: float = clampf(absf(velocity.x) / 6.0, 0.0, 1.0) * (0.0 if state == BossState.DEFEATED else 0.34)
	for i in range(_legs.size()):
		if state == BossState.TRIPLE_LEG_DRUMMING:
			if i == _drum_active_leg:
				_legs[i].rotation.z = 0.78 if i < 2 else -0.78
				_leg_calfs[i].rotation.z = -0.65
			else:
				_legs[i].rotation.z = sin(_anim_time * 16.0 + float(i) * 2.0) * 0.16
				_leg_calfs[i].rotation.z = -0.10
		elif state == BossState.SKIDDING:
			_legs[i].rotation.z = (0.52 if i < 2 else -0.46) + sin(_anim_time * 28.0 + float(i)) * 0.14
			_leg_calfs[i].rotation.z = -0.35
		elif state == BossState.DEFEATED:
			_legs[i].rotation.z = 0.18 if i < 2 else -0.22
			_leg_calfs[i].rotation.z = -0.32
		else:
			var p_off: float = float(i) * 2.094
			_legs[i].rotation.z = sin(_anim_time * 10.5 + p_off) * walk_amp
			_leg_calfs[i].rotation.z = maxf(0.0, -cos(_anim_time * 10.5 + p_off)) * walk_amp * 0.65

	if _listen_beam != null:
		_listen_beam.visible = (state == BossState.LISTEN_LUMP)

	# 听诊声波扇扫光锥（连接头部瓷盘到甲板 _sweep_current_x！）
	if _scan_cone != null and _scan_cone_mat != null:
		var show_cone: bool = (state == BossState.STETHOSCOPE_SCAN_SWEEP)
		_scan_cone.visible = show_cone
		if show_cone:
			var head_world: Vector3 = _head_pivot.global_position if _head_pivot != null else global_position + Vector3(_facing * 0.9, 3.0, 0.0)
			var deck_target := Vector3(_sweep_current_x, 0.08, 0.45)
			var span: Vector3 = deck_target - head_world
			var len_val: float = maxf(1.2, Vector2(span.x, span.y).length())
			_scan_cone.global_position = (head_world + deck_target) * 0.5
			_scan_cone.scale = Vector3(1.0, len_val, 1.0)
			_scan_cone.rotation = Vector3(0.0, 0.0, atan2(span.y, span.x) + PI * 0.5)
			if _sweep_phase == 0:
				_scan_cone_mat.albedo_color = Color(0.28, 0.94, 1.0, 0.24 + 0.14 * sin(_anim_time * 28.0))
			else:
				_scan_cone_mat.albedo_color = Color(0.32, 0.98, 1.0, 0.56)

	if _scan_deck_disc != null:
		_scan_deck_disc.visible = (state == BossState.STETHOSCOPE_SCAN_SWEEP)
		if _scan_deck_disc.visible:
			_scan_deck_disc.global_position = Vector3(_sweep_current_x, 0.08, 0.48)
			var disc_s: float = 0.92 + 0.14 * sin(_anim_time * 28.0)
			_scan_deck_disc.scale = Vector3(disc_s, disc_s, 1.0)

	if _red_laser != null:
		var show_laser: bool = (state == BossState.PISTON_DASH_TELEGRAPH)
		_red_laser.visible = show_laser
		if show_laser:
			var start_x: float = global_position.x + _charge_dir * 0.9
			var end_x: float = ARENA_MAX_X if _charge_dir > 0.0 else ARENA_MIN_X
			var length: float = maxf(0.5, absf(end_x - start_x))
			_red_laser.scale = Vector3(length, 1.0 + 0.35 * sin(_anim_time * 36.0), 1.0)
			_red_laser.global_position = Vector3((start_x + end_x) * 0.5, global_position.y + 1.05, 0.45)

	if _drop_laser != null:
		var show_drop: bool = (state == BossState.OVERHEAD_AIM) or (state == BossState.CATWALK_STALK_SNIPE and (_snipe_subphase == &"dive_aim" or _snipe_subphase == &"dive"))
		_drop_laser.visible = show_drop
		if show_drop:
			_drop_laser.global_position = Vector3(_snipe_dive_x if state == BossState.CATWALK_STALK_SNIPE else global_position.x, CATWALK_Y * 0.5, 0.35)

	if _telegraph_crest != null:
		match state:
			BossState.PISTON_DASH_TELEGRAPH, BossState.PISTON_DASH_ACTIVE:
				_telegraph_crest.text = "D-83 红激光! [B+LB] 滑撞橙墙!"
				_telegraph_crest.modulate = Color(1.0, 0.46, 0.20)
			BossState.CALIPER_JAB_TELEGRAPH, BossState.CALIPER_JAB_ACTIVE:
				_telegraph_crest.text = "[LB] 轻弹反!"
				_telegraph_crest.modulate = Color(1.0, 0.92, 0.32)
			BossState.STETHOSCOPE_SCAN_SWEEP:
				_telegraph_crest.text = "声波扇扫 · 跳躲青圈!"
				_telegraph_crest.modulate = Color(0.36, 0.96, 1.0)
			BossState.STEAM_GEYSER_RING:
				_telegraph_crest.text = "泄压喷泉 · 走位穿缝!"
				_telegraph_crest.modulate = Color(1.0, 0.68, 0.24)
			BossState.CATWALK_STALK_SNIPE:
				_telegraph_crest.text = "高台狙击 · [LB] 吞罐!" if _snipe_subphase == &"stalk" else "俯冲预警! 诱砸漏口!"
				_telegraph_crest.modulate = Color(1.0, 0.84, 0.28)
			BossState.TRIPLE_LEG_DRUMMING:
				_telegraph_crest.text = "三足连踏 · 跳躲涟漪!"
				_telegraph_crest.modulate = Color(1.0, 0.58, 0.24)
			BossState.LISTEN_LUMP:
				_telegraph_crest.text = "听包中! 快按 Y 照管!"
				_telegraph_crest.modulate = Color(0.46, 0.96, 1.0)
			BossState.VACUUM_ALARM:
				_telegraph_crest.text = "1.0g 真空! Y 骨传导!"
				_telegraph_crest.modulate = Color(0.42, 0.95, 1.0)
			BossState.OVERHEAD_AIM:
				_telegraph_crest.text = "跃砸预警!"
				_telegraph_crest.modulate = Color(1.0, 0.56, 0.20)
			_:
				_telegraph_crest.text = ""

	if _skid_aura != null:
		_skid_aura.visible = (state == BossState.SKIDDING)
		if _skid_aura.visible:
			_skid_aura.rotation.z += delta * 12.0


func _spawn_boss_popup(text: String, color: Color) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 44
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.05, 0.08, 0.10, 0.95)
	lbl.modulate = color
	if _popup_font != null:
		lbl.font = _popup_font
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = Vector3(global_position.x, global_position.y + 3.85, 0.8)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.05, 0.88).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.88).set_delay(0.28)
	tw.chain().tween_callback(lbl.queue_free)
