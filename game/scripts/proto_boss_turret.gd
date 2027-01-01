extends Node3D

## 07 / C-03「双轨炮台 Boss · 衡冠龙门机」精密龙门校准坞总控
## 场地：34.0m × 18.0m 1.0g 真 2D XY 侧视平台（X ∈ [-17, 17], Y ∈ [0, 18]）
## - 地面 4 个显式黄铜校准卡位槽：x = -9.0, -3.0, +3.0, +9.0（保证改写机偶 100% 穿心必中！）
## - 左右高位平台 y = 4.5m + 顶部黄色龙门桁架与 3 个 RT 抓钩吊环
## - 同屏严禁超过 2 条预瞄带：暗红水平带（夯轨撞车） & 冰青 ±45° 斜带（剪翼锯偶，弹墙 1 次！）
## - 蓄力预瞄时夕阳背景平滑压暗 35%
## - 4 种清晰反击：
##   1) X/J 越车下劈 pogo + 护盾 2 HP / 敞核狂暴 3 HP/刀
##   2) B+LB 应急弹开（特意弱化为擦撞 5 HP，配偏闷铁响与 Y 铜铃波纹！） + D-60 吞定位钢珠隔空遥控翻铃
##   3) Y 贴近敲钟（<= 6.0m，0.15s 无敌帧 + 顿帧！）改写为亮青金我方态（12 HP，铆锤跳机灌顶 14 HP！）
##      或 LT 强行易位信标（亮框锁定最佳未反转机偶，换位并翻转为我方态！）
##   4) ★ 十字交叉双撞击：0.9s 内 2 台不同轨迹的改写机偶命中 Boss → 20 HP + 金色大 X 爆闪 + 4.0s 敞核狂暴！

const BossTurretScript := preload("res://scripts/boss_turret.gd")

const HALL_MIN_X: float = -17.0
const HALL_MAX_X: float = 17.0
const FLOOR_Y: float = 0.0
const CEILING_Y: float = 18.0
const SOCKET_XS: Array[float] = [-9.0, -3.0, 3.0, 9.0]

const RAIL_LANE_Y: float = 1.05
const RAIL_SPEED_P1: float = 10.0
const RAIL_SPEED_P2: float = 12.2
const SAW_SPEED_P1: float = 10.8
const SAW_SPEED_P2: float = 13.0
const HOPPER_GRAVITY: float = 24.0
const FRIENDLY_SPEED: float = 19.0
const DEFLECTED_SPEED: float = 15.0

const HIJACK_RADIUS: float = 6.0
const HIJACK_INVULN_DURATION: float = 0.15
const CROSS_HIT_WINDOW: float = 1.20
const OVERHEAT_DURATION: float = 2.50
const SWALLOW_REMOTE_FLIP_RADIUS: float = 1.35
const RECLAIM_SAFE_SPEED: float = 11.5
const RECLAIM_GRACE_AGE: float = 0.22
const MAX_ACTIVE_DRONES: int = 4
const OPENING_DEMO_DURATION: float = 1.85

const PLAYER_START_POS := Vector3(-12.0, 0.85, 0.0)


class TurretDrone:
	extends CharacterBody3D

	enum Kind { RAIL_CAR, SAW_DRONE, HOPPER_HAMMER }
	enum State { TELEGRAPH, ACTIVE, FRIENDLY_DASH, DEFLECTED, OVERHEAT, BOW_RETIRED }

	var controller: Node = null
	var kind: Kind = Kind.RAIL_CAR
	var kind_name: StringName = &"rail"
	var state: State = State.TELEGRAPH
	var vel: Vector2 = Vector2.ZERO
	var bounces_left: int = 0
	var state_timer: float = 0.0
	var friendly_age: float = 0.0
	var life_timer: float = 9.0
	var bell_ripple_timer: float = 0.0
	var has_hit_boss: bool = false
	var target_boss_pos: Vector2 = Vector2(3.0, 1.85)
	var is_friendly: bool = false
	var is_demo: bool = false
	var saw_spin: float = 0.0

	# 鸭子类型兼容字段（供 eevo_player.gd 读取）
	var max_hp: int = 99
	var is_defeated: bool = false
	var is_grabbed: bool = false
	var is_flung: bool = false
	var stun_timer: float = 0.0
	var is_telegraphing: bool = true
	var is_parryable: bool = true
	var attack_weight: StringName = &"light"

	var body_root: Node3D
	var body_mat: StandardMaterial3D
	var accent_mat: StandardMaterial3D
	var bell_mesh: MeshInstance3D
	var bell_mat: StandardMaterial3D
	var bell_ripple: MeshInstance3D
	var bell_ripple_mat: StandardMaterial3D
	var prompt_label: Label3D = null
	var saw_blade: Node3D = null
	var col_shape: CollisionShape3D

	func _init() -> void:
		axis_lock_linear_z = true
		collision_layer = 2
		collision_mask = 0

	func setup(ctrl: Node, drone_kind: Kind, start_pos: Vector3, init_vel: Vector2, tele_dur: float) -> void:
		controller = ctrl
		kind = drone_kind
		state = State.TELEGRAPH
		vel = init_vel
		state_timer = tele_dur
		global_position = Vector3(start_pos.x, start_pos.y, 0.0)
		is_friendly = false
		is_defeated = false
		is_telegraphing = true
		is_parryable = true
		attack_weight = &"light"
		match kind:
			Kind.RAIL_CAR:
				kind_name = &"rail"
				bounces_left = 0
			Kind.SAW_DRONE:
				kind_name = &"saw"
				bounces_left = 1
			Kind.HOPPER_HAMMER:
				kind_name = &"hopper"
				bounces_left = 0
		if not is_demo:
			add_to_group(&"enemies")
		add_to_group(&"turret_drones")
		add_to_group(&"swallow_targets")
		_build_mesh()
		_apply_faction_colors()

	func _build_mesh() -> void:
		col_shape = CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.72 if kind == Kind.RAIL_CAR else 0.68
		col_shape.shape = sph
		add_child(col_shape)

		body_root = Node3D.new()
		add_child(body_root)

		body_mat = StandardMaterial3D.new()
		body_mat.roughness = 0.34
		body_mat.metallic = 0.45

		accent_mat = StandardMaterial3D.new()
		accent_mat.emission_enabled = true
		accent_mat.emission_energy_multiplier = 1.6

		bell_mat = StandardMaterial3D.new()
		bell_mat.albedo_color = Color(0.98, 0.80, 0.28)
		bell_mat.metallic = 0.86
		bell_mat.roughness = 0.22
		bell_mat.emission_enabled = true
		bell_mat.emission = Color(1.0, 0.84, 0.26)
		bell_mat.emission_energy_multiplier = 0.75

		if kind == Kind.RAIL_CAR:
			# 夯轨撞车：低矮红装甲撞锤车 + 前撞钢杠 + 顶置小铜铃
			var chassis := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(1.52, 0.74, 0.96)
			chassis.mesh = cm
			chassis.set_surface_override_material(0, body_mat)
			body_root.add_child(chassis)

			var ram := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(1.72, 0.32, 1.06)
			ram.mesh = rm
			ram.position = Vector3(0.0, -0.05, 0.0)
			ram.set_surface_override_material(0, accent_mat)
			body_root.add_child(ram)

			var wheel_m := CylinderMesh.new()
			wheel_m.top_radius = 0.24
			wheel_m.bottom_radius = 0.24
			wheel_m.height = 1.08
			for wx in [-0.46, 0.46]:
				var w := MeshInstance3D.new()
				w.mesh = wheel_m
				w.rotation = Vector3(PI * 0.5, 0.0, 0.0)
				w.position = Vector3(wx, -0.34, 0.0)
				w.set_surface_override_material(0, bell_mat)
				body_root.add_child(w)
		elif kind == Kind.SAW_DRONE:
			# 剪翼锯偶：旋翼冰青圆锯盘 + 双侧护翼 + 铜铃
			saw_blade = Node3D.new()
			body_root.add_child(saw_blade)
			var disc := MeshInstance3D.new()
			var dm := CylinderMesh.new()
			dm.top_radius = 0.68
			dm.bottom_radius = 0.68
			dm.height = 0.16
			dm.radial_segments = 16
			disc.mesh = dm
			disc.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			disc.set_surface_override_material(0, accent_mat)
			saw_blade.add_child(disc)
			var tooth_m := BoxMesh.new()
			tooth_m.size = Vector3(1.56, 0.20, 0.20)
			for i in range(4):
				var t := MeshInstance3D.new()
				t.mesh = tooth_m
				t.rotation = Vector3(0.0, 0.0, float(i) * PI * 0.25)
				t.set_surface_override_material(0, body_mat)
				saw_blade.add_child(t)
		else:
			# 铆锤跳机：高弧黄铜弹簧腿 + 重铁锤头 + 铜铃
			var hammer := MeshInstance3D.new()
			var hm := CylinderMesh.new()
			hm.top_radius = 0.48
			hm.bottom_radius = 0.64
			hm.height = 0.78
			hammer.mesh = hm
			hammer.position = Vector3(0.0, 0.20, 0.0)
			hammer.set_surface_override_material(0, body_mat)
			body_root.add_child(hammer)
			var band := MeshInstance3D.new()
			var bm := TorusMesh.new()
			bm.inner_radius = 0.46
			bm.outer_radius = 0.62
			bm.rings = 20
			bm.ring_segments = 8
			band.mesh = bm
			band.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			band.position = Vector3(0.0, 0.16, 0.0)
			band.set_surface_override_material(0, accent_mat)
			body_root.add_child(band)
			var stem := MeshInstance3D.new()
			var sm := CylinderMesh.new()
			sm.top_radius = 0.14
			sm.bottom_radius = 0.22
			sm.height = 0.52
			stem.mesh = sm
			stem.position = Vector3(0.0, -0.34, 0.0)
			stem.set_surface_override_material(0, bell_mat)
			body_root.add_child(stem)

		# 通用顶部 Y 铜铃（放大并带呼吸金光，远景 z=29m 一眼认出“敲响我能改道！”）
		bell_mesh = MeshInstance3D.new()
		var b_cyl := CylinderMesh.new()
		b_cyl.top_radius = 0.20
		b_cyl.bottom_radius = 0.40
		b_cyl.height = 0.42
		bell_mesh.mesh = b_cyl
		bell_mesh.position = Vector3(0.0, 0.72, 0.28)
		bell_mesh.set_surface_override_material(0, bell_mat)
		body_root.add_child(bell_mesh)

		# B+LB 后亮起的 Y 铜铃教学波纹环
		bell_ripple_mat = StandardMaterial3D.new()
		bell_ripple_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bell_ripple_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bell_ripple_mat.albedo_color = Color(1.0, 0.90, 0.28, 0.92)
		bell_ripple = MeshInstance3D.new()
		var tr := TorusMesh.new()
		tr.inner_radius = 0.72
		tr.outer_radius = 0.88
		tr.rings = 28
		tr.ring_segments = 8
		bell_ripple.mesh = tr
		bell_ripple.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		bell_ripple.position = Vector3(0.0, 0.62, 0.30)
		bell_ripple.set_surface_override_material(0, bell_ripple_mat)
		bell_ripple.visible = false
		body_root.add_child(bell_ripple)

		# 头顶大白话互动提示牌（靠近 <= 6.0m 时亮金弹出 [Y] 敲铃反砸!）
		prompt_label = Label3D.new()
		prompt_label.position = Vector3(0.0, 1.38, 0.55)
		prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		prompt_label.no_depth_test = true
		prompt_label.font_size = 38
		prompt_label.pixel_size = 0.011
		prompt_label.outline_size = 8
		prompt_label.outline_modulate = Color(0.04, 0.05, 0.08, 0.96)
		prompt_label.text = "[Y] 敲铃"
		prompt_label.visible = false
		body_root.add_child(prompt_label)

	func _apply_faction_colors() -> void:
		if state == State.OVERHEAT:
			body_mat.albedo_color = Color(0.24, 0.24, 0.26)
			accent_mat.albedo_color = Color(0.36, 0.32, 0.28)
			accent_mat.emission = Color(0.26, 0.20, 0.14)
			accent_mat.emission_energy_multiplier = 0.35
			bell_mat.emission_energy_multiplier = 0.1
			return
		if state == State.BOW_RETIRED:
			body_mat.albedo_color = Color(0.88, 0.86, 0.82)
			accent_mat.albedo_color = Color(1.0, 0.82, 0.42)
			accent_mat.emission = Color(1.0, 0.78, 0.34)
			accent_mat.emission_energy_multiplier = 0.65
			bell_mat.emission_energy_multiplier = 0.2
			return
		if is_friendly:
			# D-68 统一我方视觉：亮青白 + 熔金环！
			body_mat.albedo_color = Color(0.22, 0.96, 1.0)
			body_mat.emission_enabled = true
			body_mat.emission = Color(0.18, 0.92, 1.0)
			body_mat.emission_energy_multiplier = 1.9
			accent_mat.albedo_color = Color(1.0, 0.88, 0.26)
			accent_mat.emission = Color(1.0, 0.84, 0.22)
			accent_mat.emission_energy_multiplier = 2.8
			bell_mat.emission_energy_multiplier = 3.0
		elif state == State.DEFLECTED:
			body_mat.albedo_color = Color(0.68, 0.64, 0.58)
			body_mat.emission_enabled = false
			accent_mat.albedo_color = Color(0.95, 0.66, 0.28)
			accent_mat.emission = Color(0.92, 0.56, 0.18)
			accent_mat.emission_energy_multiplier = 1.1
			bell_mat.emission_energy_multiplier = 2.4
		else:
			body_mat.emission_enabled = false
			if kind == Kind.RAIL_CAR:
				body_mat.albedo_color = Color(0.42, 0.16, 0.16)
				accent_mat.albedo_color = Color(0.96, 0.22, 0.18)
				accent_mat.emission = Color(0.96, 0.18, 0.14)
				accent_mat.emission_energy_multiplier = 1.85
			elif kind == Kind.SAW_DRONE:
				body_mat.albedo_color = Color(0.18, 0.28, 0.36)
				accent_mat.albedo_color = Color(0.32, 0.90, 1.0)
				accent_mat.emission = Color(0.28, 0.86, 1.0)
				accent_mat.emission_energy_multiplier = 1.95
			else:
				body_mat.albedo_color = Color(0.48, 0.32, 0.18)
				accent_mat.albedo_color = Color(1.0, 0.58, 0.16)
				accent_mat.emission = Color(1.0, 0.50, 0.12)
				accent_mat.emission_energy_multiplier = 1.85
			bell_mat.emission_energy_multiplier = 0.85

	func set_friendly_state(goal_xy: Vector2, launch_vel: Vector2) -> void:
		is_friendly = true
		state = State.FRIENDLY_DASH
		friendly_age = 0.0
		vel = launch_vel
		target_boss_pos = goal_xy
		is_telegraphing = false
		is_parryable = false
		bell_ripple_timer = 0.55
		if is_in_group(&"swallow_targets"):
			remove_from_group(&"swallow_targets")
		_apply_faction_colors()

	func reclaim_to_enemy(new_vel: Vector2) -> void:
		is_friendly = false
		state = State.ACTIVE
		vel = new_vel
		is_telegraphing = true
		is_parryable = true
		bell_ripple_timer = 0.50
		if not is_in_group(&"swallow_targets"):
			add_to_group(&"swallow_targets")
		_apply_faction_colors()

	func trigger_deflect_glance(launch_vel: Vector2) -> void:
		is_friendly = false
		state = State.DEFLECTED
		vel = launch_vel
		bell_ripple_timer = 0.85
		is_telegraphing = false
		is_parryable = false
		_apply_faction_colors()

	func trigger_overheat() -> void:
		state = State.OVERHEAT
		state_timer = OVERHEAT_DURATION
		vel = Vector2(0.0, 0.0)
		is_friendly = false
		is_defeated = true
		is_telegraphing = false
		is_parryable = false
		if is_in_group(&"enemies"):
			remove_from_group(&"enemies")
		if is_in_group(&"swallow_targets"):
			remove_from_group(&"swallow_targets")
		if col_shape != null:
			col_shape.set_deferred("disabled", true)
		_apply_faction_colors()

	func set_bow_retired() -> void:
		state = State.BOW_RETIRED
		vel = Vector2.ZERO
		is_friendly = false
		is_defeated = true
		is_telegraphing = false
		is_parryable = false
		if is_in_group(&"enemies"):
			remove_from_group(&"enemies")
		if is_in_group(&"swallow_targets"):
			remove_from_group(&"swallow_targets")
		if col_shape != null:
			col_shape.set_deferred("disabled", true)
		_apply_faction_colors()

	func get_hit_center() -> Vector3:
		return global_position

	func get_hit_half_extents() -> Vector2:
		return Vector2(0.76, 0.64) if kind == Kind.RAIL_CAR else Vector2(0.72, 0.72)

	func get_attack_weight() -> StringName:
		return attack_weight

	func allows_safe_bounce() -> bool:
		return true

	func take_damage(_amount: int, hit_dir: Vector3, _cause_stun: bool = false, _ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
		if state == State.OVERHEAT or state == State.BOW_RETIRED:
			return false
		# D-60 吞弹反吐隔空打响铜铃 → 遥控翻转为亮青我方态！
		if hit_source == &"swallow_shot" and not is_friendly:
			if controller != null and controller.has_method("hijack_drone"):
				controller.call("hijack_drone", self, &"swallow_remote")
			return true
		# X/J 鞭击：保留机偶以便策反，但返回 true 让玩家下劈 pogo 稳定弹起 & 刷新空冲！
		if hit_source == &"whip":
			bell_ripple_timer = 0.45
			if controller != null and controller.has_method("on_drone_whip_pogo"):
				controller.call("on_drone_whip_pogo", self, hit_dir)
			return true
		return false

	func on_parried(from_pos: Vector3, _parry_tier: StringName = &"light") -> void:
		if state == State.OVERHEAT or state == State.BOW_RETIRED or is_friendly:
			return
		# 轻 LB 仅安全推开并亮起 Y 铜铃提示（弱化 B+LB/LB，突出 Y 改道与十字双撞）
		var away_x: float = signf(global_position.x - from_pos.x)
		if absf(away_x) < 0.1:
			away_x = 1.0
		vel.x = away_x * maxf(absf(vel.x), 8.5)
		bell_ripple_timer = 0.75

	func on_heavy_parried(from_pos: Vector3, aim_dir: Vector3) -> void:
		if state == State.OVERHEAT or state == State.BOW_RETIRED or is_friendly:
			return
		if controller != null and controller.has_method("deflect_drone_emergency"):
			controller.call("deflect_drone_emergency", self, from_pos, aim_dir)

	func apply_stun(_duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
		pass

	func update_visuals(delta: float) -> void:
		if saw_blade != null and state != State.OVERHEAT and state != State.BOW_RETIRED:
			saw_blade.rotation.z += delta * (14.0 if is_friendly else 9.0)
		if state == State.BOW_RETIRED and body_root != null:
			body_root.rotation.z = lerpf(body_root.rotation.z, -0.34, minf(1.0, delta * 4.5))
			body_root.position.y = lerpf(body_root.position.y, -0.18, minf(1.0, delta * 4.5))
		elif state == State.OVERHEAT and body_root != null:
			body_root.scale = body_root.scale.lerp(Vector3(0.84, 0.72, 0.84), minf(1.0, delta * 5.0))
		if bell_ripple_timer > 0.0:
			bell_ripple_timer = maxf(0.0, bell_ripple_timer - delta)
			bell_ripple.visible = true
			var t: float = 1.0 - (bell_ripple_timer / 0.85)
			bell_ripple.scale = Vector3.ONE * lerpf(0.65, 2.35, clampf(t, 0.0, 1.0))
			bell_ripple_mat.albedo_color.a = clampf(1.0 - t, 0.0, 1.0)
		else:
			bell_ripple.visible = false


@onready var camera: Camera3D = $Camera3D
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var audio_chime: AudioChime = $AudioChime
@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: Node3D = $BossTurret
@onready var decor_root: Node3D = $DockDecor
@onready var parts_root: Node3D = $TurretParts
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
@onready var socket_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/SocketStatusLabel
@onready var cross_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/CrossStatusLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var primary_hint_label: Label = $HUD/TopBanner/Panel/PrimaryHintLabel

# 对外可读运行统计（供 HUD 与冒烟测试校验）
var active_drones: Array[TurretDrone] = []
var cross_window_timer: float = 0.0
var last_drone_hit_kind: StringName = &""
var hijack_invuln_timer: float = 0.0
var hijack_count: int = 0
var remote_flip_count: int = 0
var lt_swap_count: int = 0
var deflect_count: int = 0
var cross_hit_count: int = 0
var reclaimed_count: int = 0
var spawn_rail_count: int = 0
var spawn_saw_count: int = 0
var spawn_hopper_count: int = 0
var last_cross_damage: int = 0
var backdrop_dim_factor: float = 1.0
var best_swap_drone: TurretDrone = null
var active_preaim_band_count: int = 0
var chamber_gravity_g: float = 1.0
var in_vacuum_mode: bool = false
var opening_demo_active: bool = false
var opening_demo_timer: float = 0.0
var opening_demo_completed: bool = false

var _prev_retry_down: bool = false
var _prev_ultimate_down: bool = false
var _lt_consumed_this_frame: bool = false
var _pending_restore_oc: float = -1.0
var _hitstop_end_usec: int = 0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _toast_timer: float = 0.0
var _anim_time: float = 0.0
var _defeat_lineup_spawned: bool = false
var _base_light_energy: float = 1.28
var _base_ambient_energy: float = 0.96
var _base_backdrop_color := Color(0.24, 0.14, 0.13)

var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont
var _socket_mats: Array[StandardMaterial3D] = []
var _backdrop_mat: StandardMaterial3D = null
var _red_band: MeshInstance3D = null
var _red_band_mat: StandardMaterial3D = null
var _red_band_timer: float = 0.0
var _cyan_band_a: MeshInstance3D = null
var _cyan_band_b: MeshInstance3D = null
var _cyan_band_mat: StandardMaterial3D = null
var _cyan_band_timer: float = 0.0
var _swap_bracket: Node3D = null
var _swap_bracket_mat: StandardMaterial3D = null
var _defeat_rigs: Array[TurretDrone] = []


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	if hall_light != null:
		_base_light_energy = hall_light.light_energy
	if world_env != null and world_env.environment != null:
		_base_ambient_energy = world_env.environment.ambient_light_energy

	_build_warm_sunset_backdrop()
	_build_calibration_sockets()
	_build_gantry_truss_visuals()
	_build_preaim_track_bands()
	_build_lt_swap_bracket()
	_build_hp_pips()
	_apply_cjk_system_font()

	if player != null:
		player.collision_mask = 1
		player.audio_chime = audio_chime
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_on_player_state_feedback)
		player.chime_started.connect(_on_player_chime_started)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if boss != null:
		boss.set("audio_chime", audio_chime)
		boss.call("set_player_ref", player)
		boss.call("set_incoming_friendly_checker", _has_active_friendly_drone)
		boss.connect("hp_changed", _on_boss_hp_changed)
		boss.connect("phase_changed", _on_boss_phase_changed)
		boss.connect("spawn_drone_requested", _on_boss_spawn_drone)
		boss.connect("reclaim_pulse_requested", _on_boss_reclaim_pulse)
		boss.connect("socket_changed", _on_boss_socket_changed)
		boss.connect("boss_feedback", _show_toast)
		boss.connect("camera_shake_requested", _on_camera_shake)
		boss.connect("hitstop_requested", _on_hitstop)
		boss.connect("defeated_signal", _on_boss_defeated)
		boss.call("wake_up")

	if retry_button != null:
		retry_button.pressed.connect(reset_fight)

	if camera != null:
		camera.position = Vector3(0.0, 8.6, 29.0)
		camera.rotation = Vector3.ZERO
		camera.fov = 42.0

	_refresh_player_hud()
	_refresh_boss_hud()
	_refresh_primary_hint_banner()
	_show_toast("开场演示：等红车靠近按 [Y] 敲响铜铃，它就会掉头撞 Boss！", Color(1.0, 0.90, 0.28))
	call_deferred("start_opening_demo")


func _exit_tree() -> void:
	_hitstop_end_usec = 0
	Engine.time_scale = 1.0


func _process(_delta: float) -> void:
	# 用真实墙上时钟安全结束顿帧，杜绝 reset/exit 后 Engine.time_scale 卡在慢镜！
	if _hitstop_end_usec > 0:
		if player != null and player.has_swallowed_projectile:
			_hitstop_end_usec = 0
		elif Time.get_ticks_usec() >= _hitstop_end_usec:
			_hitstop_end_usec = 0
			Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_toast_timer = maxf(0.0, _toast_timer - delta)
	if _toast_timer <= 0.0 and toast_label != null and toast_label.text != "":
		toast_label.text = ""
	hijack_invuln_timer = maxf(0.0, hijack_invuln_timer - delta)
	cross_window_timer = maxf(0.0, cross_window_timer - delta)
	if cross_window_timer <= 0.0:
		last_drone_hit_kind = &""

	# R 秒重打边沿检测
	var r_down: bool = Input.is_physical_key_pressed(KEY_R)
	if r_down and not _prev_retry_down:
		reset_fight()
		_prev_retry_down = r_down
		return
	_prev_retry_down = r_down

	# 拦截 LT/Q 强行易位信标（Parent 先于 Child 运行，保证单次只耗 1 格爆槽不触发重复大招！）
	_lt_consumed_this_frame = false
	var holding_ult: bool = Input.is_action_pressed(&"ultimate")
	var just_ult: bool = (not _prev_ultimate_down) and (holding_ult or Input.is_action_just_pressed(&"ultimate"))
	_prev_ultimate_down = holding_ult
	if just_ult and player != null and player.overcharge_energy >= 100.0 - 0.001 and not player.has_swallowed_projectile and player.current_state != EevoPlayer.MoveState.RESPAWN:
		_update_best_swap_drone()
		if best_swap_drone != null and trigger_lt_swap():
			_lt_consumed_this_frame = true
			_pending_restore_oc = maxf(0.0, player.overcharge_energy - 100.0)
			player.overcharge_energy = 0.0
			call_deferred("_restore_player_overcharge")

	# D-60 真时停时冻结机偶运动与预瞄带
	if player != null and player.has_swallowed_projectile:
		_update_camera_shake(delta)
		return

	_tick_drones(delta)
	_check_swallow_remote_bell_hits()
	_update_drone_y_prompts()
	_update_preaim_bands(delta)
	_update_best_swap_drone()
	_update_swap_bracket_visual()
	_update_socket_glows()
	_update_backdrop_dimming(delta)
	_update_camera_shake(delta)
	_refresh_primary_hint_banner()
	_refresh_boss_hud()


func _restore_player_overcharge() -> void:
	if _pending_restore_oc >= 0.0 and player != null:
		player.overcharge_energy = _pending_restore_oc
		_pending_restore_oc = -1.0
		player.stats_changed.emit()
		_refresh_player_hud()


## ── 1. 夕阳暖廊背景与工业拱梁（蓄力压暗 35%，零黑白棋盘格！）──
func _build_warm_sunset_backdrop() -> void:
	if decor_root == null:
		return
	_backdrop_mat = StandardMaterial3D.new()
	_backdrop_mat.albedo_color = _base_backdrop_color
	_backdrop_mat.roughness = 0.88
	var bg := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(50.0, 28.0, 0.4)
	bg.mesh = bm
	bg.position = Vector3(0.0, 9.0, -5.8)
	bg.set_surface_override_material(0, _backdrop_mat)
	decor_root.add_child(bg)

	# 夕阳暖琥珀地平带 + 高拱窗
	var band_mat := StandardMaterial3D.new()
	band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	band_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	band_mat.albedo_color = Color(0.95, 0.56, 0.28, 0.24)
	var horizon := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(44.0, 4.8, 0.2)
	horizon.mesh = hm
	horizon.position = Vector3(0.0, 5.2, -5.3)
	horizon.set_surface_override_material(0, band_mat)
	decor_root.add_child(horizon)

	var win_mat := StandardMaterial3D.new()
	win_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	win_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	win_mat.albedo_color = Color(1.0, 0.72, 0.36, 0.16)
	var win_m := BoxMesh.new()
	win_m.size = Vector3(3.6, 10.5, 0.1)
	for wx in [-12.0, -4.0, 4.0, 12.0]:
		var win := MeshInstance3D.new()
		win.mesh = win_m
		win.position = Vector3(wx, 8.6, -4.9)
		win.set_surface_override_material(0, win_mat)
		decor_root.add_child(win)

	# 瓷白钢构立柱
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.76, 0.74, 0.70)
	pillar_mat.metallic = 0.28
	pillar_mat.roughness = 0.52
	var pm := BoxMesh.new()
	pm.size = Vector3(0.72, 18.0, 0.72)
	for px in [-15.0, -7.5, 0.0, 7.5, 15.0]:
		var p := MeshInstance3D.new()
		p.mesh = pm
		p.position = Vector3(px, 9.0, -4.2)
		p.set_surface_override_material(0, pillar_mat)
		decor_root.add_child(p)


## ── 2. 地面 4 个显式黄铜校准卡位槽（保证改写机偶 100% 穿心必中！）──
func _build_calibration_sockets() -> void:
	_socket_mats.clear()
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.11, 0.12, 0.15)
	dark_mat.roughness = 0.75

	var pad_mesh := CylinderMesh.new()
	pad_mesh.top_radius = 1.65
	pad_mesh.bottom_radius = 1.85
	pad_mesh.height = 0.16
	pad_mesh.radial_segments = 24

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.48
	ring_mesh.outer_radius = 1.76
	ring_mesh.rings = 32
	ring_mesh.ring_segments = 10

	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(3.1, 0.08, 0.18)

	for i in range(SOCKET_XS.size()):
		var sx: float = SOCKET_XS[i]
		var sock := Node3D.new()
		sock.name = "CalibrationSocket_%d" % i
		sock.add_to_group(&"calibration_sockets")
		sock.position = Vector3(sx, 0.0, 0.0)
		parts_root.add_child(sock)

		var base := MeshInstance3D.new()
		base.mesh = pad_mesh
		base.position = Vector3(0.0, 0.04, 0.0)
		base.set_surface_override_material(0, dark_mat)
		sock.add_child(base)

		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.90, 0.70, 0.26)
		smat.metallic = 0.80
		smat.roughness = 0.26
		smat.emission_enabled = true
		smat.emission = Color(0.98, 0.76, 0.24)
		smat.emission_energy_multiplier = 0.45
		_socket_mats.append(smat)

		var ring := MeshInstance3D.new()
		ring.mesh = ring_mesh
		ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		ring.position = Vector3(0.0, 0.11, 0.0)
		ring.set_surface_override_material(0, smat)
		sock.add_child(ring)

		var cross_bar := MeshInstance3D.new()
		cross_bar.mesh = bar_mesh
		cross_bar.position = Vector3(0.0, 0.09, 0.0)
		cross_bar.set_surface_override_material(0, smat)
		sock.add_child(cross_bar)

		# 大白话槽位编号灯牌（1/2/3/4）
		var slot_lbl := Label3D.new()
		slot_lbl.text = "#%d" % (i + 1)
		slot_lbl.position = Vector3(0.0, 0.34, 1.35)
		slot_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		slot_lbl.font_size = 32
		slot_lbl.pixel_size = 0.011
		slot_lbl.outline_size = 6
		slot_lbl.outline_modulate = Color(0.05, 0.05, 0.08, 0.95)
		slot_lbl.modulate = Color(0.98, 0.84, 0.36)
		if _sys_font != null:
			slot_lbl.font = _sys_font
		sock.add_child(slot_lbl)

	# 贯通 4 个卡位槽的黄铜底轨线（一眼看懂 Boss 只能沿轨滑动）
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.84, 0.64, 0.24)
	rail_mat.metallic = 0.82
	rail_mat.roughness = 0.28
	var rail_m := BoxMesh.new()
	rail_m.size = Vector3(22.0, 0.08, 0.14)
	for rz in [-0.62, 0.62]:
		var rail := MeshInstance3D.new()
		rail.mesh = rail_m
		rail.position = Vector3(0.0, 0.04, rz)
		rail.set_surface_override_material(0, rail_mat)
		parts_root.add_child(rail)


## ── 3. 顶部黄色龙门桁架（视觉承托 3 个 RT 抓钩吊环）──
func _build_gantry_truss_visuals() -> void:
	if decor_root == null:
		return
	var yellow_mat := StandardMaterial3D.new()
	yellow_mat.albedo_color = Color(0.92, 0.70, 0.16)
	yellow_mat.metallic = 0.48
	yellow_mat.roughness = 0.34

	var main_beam := MeshInstance3D.new()
	var mbm := BoxMesh.new()
	mbm.size = Vector3(33.4, 0.68, 1.2)
	main_beam.mesh = mbm
	main_beam.position = Vector3(0.0, 12.2, -0.4)
	main_beam.set_surface_override_material(0, yellow_mat)
	decor_root.add_child(main_beam)

	var strut_m := CylinderMesh.new()
	strut_m.top_radius = 0.08
	strut_m.bottom_radius = 0.08
	strut_m.height = 3.2
	for ax in [-8.0, 0.0, 8.0]:
		var st := MeshInstance3D.new()
		st.mesh = strut_m
		st.position = Vector3(ax, 10.6, -0.25)
		st.set_surface_override_material(0, yellow_mat)
		decor_root.add_child(st)


## ── 4. 严格仅建 2 条预瞄轨迹带（结构性保证同屏绝不超过 2 种！）──
func _build_preaim_track_bands() -> void:
	# 带 1：暗红水平（夯轨撞车）
	_red_band_mat = StandardMaterial3D.new()
	_red_band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_red_band_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_red_band_mat.albedo_color = Color(0.76, 0.14, 0.12, 0.66)
	_red_band = MeshInstance3D.new()
	_red_band.name = "PreAimRedRailBand"
	var rbm := BoxMesh.new()
	rbm.size = Vector3(33.0, 0.34, 0.08)
	_red_band.mesh = rbm
	_red_band.position = Vector3(0.0, RAIL_LANE_Y, -0.45)
	_red_band.set_surface_override_material(0, _red_band_mat)
	_red_band.visible = false
	parts_root.add_child(_red_band)

	# 带 2：冰青 ±45° 斜带（剪翼锯偶，两段折线示出墙/顶反弹 1 次！）
	_cyan_band_mat = StandardMaterial3D.new()
	_cyan_band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cyan_band_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cyan_band_mat.albedo_color = Color(0.26, 0.90, 1.0, 0.64)
	var cbm := BoxMesh.new()
	cbm.size = Vector3(1.0, 0.24, 0.08)
	_cyan_band_a = MeshInstance3D.new()
	_cyan_band_a.name = "PreAimCyanDiagBandA"
	_cyan_band_a.mesh = cbm
	_cyan_band_a.set_surface_override_material(0, _cyan_band_mat)
	_cyan_band_a.visible = false
	parts_root.add_child(_cyan_band_a)

	_cyan_band_b = MeshInstance3D.new()
	_cyan_band_b.name = "PreAimCyanDiagBandB"
	_cyan_band_b.mesh = cbm
	_cyan_band_b.set_surface_override_material(0, _cyan_band_mat)
	_cyan_band_b.visible = false
	parts_root.add_child(_cyan_band_b)


## ── 5. LT 易位锁定亮框（自动框死场上最佳未反转机偶！）──
func _build_lt_swap_bracket() -> void:
	_swap_bracket = Node3D.new()
	_swap_bracket.name = "LTSwapLockBracket"
	_swap_bracket.visible = false
	parts_root.add_child(_swap_bracket)

	_swap_bracket_mat = StandardMaterial3D.new()
	_swap_bracket_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_swap_bracket_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_swap_bracket_mat.albedo_color = Color(0.32, 0.98, 1.0, 0.92)

	var corner_h := BoxMesh.new()
	corner_h.size = Vector3(0.46, 0.10, 0.08)
	var corner_v := BoxMesh.new()
	corner_v.size = Vector3(0.10, 0.46, 0.08)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var h := MeshInstance3D.new()
			h.mesh = corner_h
			h.position = Vector3(sx * 0.88, sy * 1.05, 0.65)
			h.set_surface_override_material(0, _swap_bracket_mat)
			_swap_bracket.add_child(h)
			var v := MeshInstance3D.new()
			v.mesh = corner_v
			v.position = Vector3(sx * 1.06, sy * 0.88, 0.65)
			v.set_surface_override_material(0, _swap_bracket_mat)
			_swap_bracket.add_child(v)


## ── 6. 机偶生成（三类轨道几何！）──
func _on_boss_spawn_drone(kind: StringName, socket_idx: int) -> void:
	spawn_drone_kind(kind, socket_idx)


func spawn_drone_kind(kind: StringName, _socket_idx: int = -1) -> TurretDrone:
	if _count_live_unretired_drones() >= MAX_ACTIVE_DRONES:
		return null
	var phase_val: int = int(boss.get("phase")) if boss != null else 1
	var px: float = player.global_position.x if player != null else -10.0

	match kind:
		&"rail":
			spawn_rail_count += 1
			var spawn_side: float = 1.0 if px < 0.0 else -1.0
			var start_pos := Vector3(spawn_side * 15.2, RAIL_LANE_Y, 0.0)
			var dir_x: float = -spawn_side
			var spd: float = RAIL_SPEED_P2 if phase_val == 2 else RAIL_SPEED_P1
			var drone := TurretDrone.new()
			drone.name = "HammerCar_%d" % spawn_rail_count
			parts_root.add_child(drone)
			drone.setup(self, TurretDrone.Kind.RAIL_CAR, start_pos, Vector2(dir_x * spd, 0.0), 0.50)
			active_drones.append(drone)
			_red_band_timer = 1.35
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
			return drone
		&"saw":
			spawn_saw_count += 1
			var from_right: bool = px < 2.0
			var sx: float = 14.2 if from_right else -14.2
			var start_pos := Vector3(sx, 8.2, 0.0)
			var dir_2d := Vector2(-1.0 if from_right else 1.0, 1.0).normalized() # 严格 ±45° 朝顶棚斜飞，弹 1 次！
			var spd: float = SAW_SPEED_P2 if phase_val == 2 else SAW_SPEED_P1
			var drone := TurretDrone.new()
			drone.name = "SawDrone_%d" % spawn_saw_count
			parts_root.add_child(drone)
			drone.setup(self, TurretDrone.Kind.SAW_DRONE, start_pos, dir_2d * spd, 0.55)
			active_drones.append(drone)
			_position_cyan_diagonal_band(Vector2(start_pos.x, start_pos.y), dir_2d)
			_cyan_band_timer = 1.50
			if audio_chime != null:
				audio_chime.play_whip_slash()
			return drone
		_:
			var hp_g: float = _effective_hopper_gravity()
			spawn_hopper_count += 1
			var spawn_x: float = clampf(boss.global_position.x + (-5.8 if px < boss.global_position.x else 5.8), -14.5, 14.5)
			var start_pos := Vector3(spawn_x, 1.15, 0.0)
			var target_x: float = clampf(px, -14.0, 14.0)
			var init_v: Vector2 = _solve_ballistic_vel(Vector2(start_pos.x, start_pos.y), Vector2(target_x, 1.15), 1.05, hp_g)
			var drone := TurretDrone.new()
			drone.name = "HopperHammer_%d" % spawn_hopper_count
			parts_root.add_child(drone)
			drone.setup(self, TurretDrone.Kind.HOPPER_HAMMER, start_pos, init_v, 0.45)
			active_drones.append(drone)
			if audio_chime != null:
				audio_chime.play_bounce_boing()
			return drone


func _count_live_unretired_drones() -> int:
	var n: int = 0
	for d in active_drones:
		if is_instance_valid(d) and d.state != TurretDrone.State.OVERHEAT and d.state != TurretDrone.State.BOW_RETIRED:
			n += 1
	return n


func _position_cyan_diagonal_band(origin: Vector2, dir: Vector2) -> void:
	if _cyan_band_a == null or _cyan_band_b == null:
		return
	var norm_d: Vector2 = dir.normalized()
	# 计算到顶棚 y=17.1 或左右墙 x=±16.1 的首个碰撞反射点
	var t_ceil: float = (17.1 - origin.y) / norm_d.y if norm_d.y > 0.01 else 999.0
	var t_wall: float = ((16.1 - origin.x) / norm_d.x) if norm_d.x > 0.01 else ((-16.1 - origin.x) / norm_d.x if norm_d.x < -0.01 else 999.0)
	var hit_ceil: bool = t_ceil < t_wall
	var t_hit: float = minf(t_ceil, t_wall)
	var hit_pt: Vector2 = origin + norm_d * maxf(0.5, t_hit)
	var ref_dir := Vector2(norm_d.x, -norm_d.y) if hit_ceil else Vector2(-norm_d.x, norm_d.y)
	var leg2_end: Vector2 = hit_pt + ref_dir * 16.0

	_place_band_segment(_cyan_band_a, origin, hit_pt)
	_place_band_segment(_cyan_band_b, hit_pt, leg2_end)


func _place_band_segment(seg: MeshInstance3D, a: Vector2, b: Vector2) -> void:
	var delta_v := b - a
	var length: float = maxf(0.1, delta_v.length())
	var mid := (a + b) * 0.5
	seg.position = Vector3(mid.x, mid.y, -0.42)
	seg.rotation = Vector3(0.0, 0.0, atan2(delta_v.y, delta_v.x))
	seg.scale = Vector3(length, 1.0, 1.0)


func _solve_ballistic_vel(start_xy: Vector2, target_xy: Vector2, flight_time: float, g: float) -> Vector2:
	var t: float = maxf(0.25, flight_time)
	var vx: float = (target_xy.x - start_xy.x) / t
	var vy: float = (target_xy.y - start_xy.y + 0.5 * g * t * t) / t
	return Vector2(vx, vy)


## ── 7. 四种反击触发（Y 策反 / D-60 遥控 / LT 易位 / B+LB 应急弹开）──
func _on_player_chime_started() -> void:
	if player == null:
		return
	var p_pos := Vector2(player.global_position.x, player.global_position.y)
	var best: TurretDrone = null
	var best_dist: float = HIJACK_RADIUS
	for d in active_drones:
		if not is_instance_valid(d) or d.is_friendly or d.state == TurretDrone.State.OVERHEAT or d.state == TurretDrone.State.BOW_RETIRED:
			continue
		var dist: float = p_pos.distance_to(Vector2(d.global_position.x, d.global_position.y))
		if dist <= best_dist:
			best_dist = dist
			best = d
	if best != null:
		hijack_drone(best, &"y_chime")


func hijack_drone(drone: TurretDrone, source: StringName = &"y_chime") -> bool:
	if not is_instance_valid(drone) or drone.is_friendly or drone.state == TurretDrone.State.OVERHEAT or drone.state == TurretDrone.State.BOW_RETIRED:
		return false
	hijack_count += 1
	if drone.is_demo:
		opening_demo_active = false
		opening_demo_completed = true
	if source == &"swallow_remote":
		remote_flip_count += 1

	var goal_xy: Vector2 = _get_boss_socket_target()
	var d_xy := Vector2(drone.global_position.x, drone.global_position.y)
	var launch_vel: Vector2
	if drone.kind == TurretDrone.Kind.HOPPER_HAMMER:
		# 铆锤跳机：高弧抛物灌顶砸 Boss！
		launch_vel = _solve_ballistic_vel(d_xy, goal_xy + Vector2(0.0, 1.35), 0.56, _effective_hopper_gravity())
	else:
		var dir := (goal_xy - d_xy).normalized()
		if dir.length_squared() < 0.01:
			dir = Vector2.RIGHT
		launch_vel = dir * FRIENDLY_SPEED

	drone.set_friendly_state(goal_xy, launch_vel)
	_spawn_burst_ring(drone.global_position + Vector3(0.0, 0.0, 0.4), Color(0.28, 0.98, 1.0), 3.0, 0.28)
	if audio_chime != null:
		audio_chime.play_parry_ding()

	if source == &"y_chime" and player != null:
		hijack_invuln_timer = HIJACK_INVULN_DURATION
		player.set("_invuln_timer", maxf(float(player.get("_invuln_timer")), HIJACK_INVULN_DURATION))
		_on_hitstop(0.05)
		_show_toast("叮！敲铃成功（0.15s 无敌）！%s 掉头撞 Boss！" % _drone_label(drone.kind), Color(0.32, 0.98, 1.0))
	elif source == &"swallow_remote":
		_show_toast("D-60 隔空敲铃！%s 倒戈冲向 Boss！" % _drone_label(drone.kind), Color(0.46, 0.98, 0.92))
	return true


func trigger_lt_swap() -> bool:
	if player == null:
		return false
	_update_best_swap_drone()
	var target: TurretDrone = best_swap_drone
	if target == null or not is_instance_valid(target):
		return false
	lt_swap_count += 1
	var old_player_pos: Vector3 = player.global_position
	var old_drone_pos: Vector3 = target.global_position

	# 交换位置（安全钳制玩家在厅内且不穿地板）
	player.global_position = Vector3(clampf(old_drone_pos.x, HALL_MIN_X + 1.2, HALL_MAX_X - 1.2), maxf(0.85, old_drone_pos.y), 0.0)
	player.velocity = Vector3.ZERO
	target.global_position = Vector3(clampf(old_player_pos.x, HALL_MIN_X + 1.4, HALL_MAX_X - 1.4), maxf(1.05, old_player_pos.y), 0.0)

	hijack_invuln_timer = 0.25
	player.set("_invuln_timer", maxf(float(player.get("_invuln_timer")), 0.25))
	hijack_drone(target, &"lt_swap")
	_spawn_burst_ring(old_player_pos + Vector3(0.0, 0.0, 0.4), Color(1.0, 0.88, 0.28), 2.8, 0.26)
	_spawn_burst_ring(old_drone_pos + Vector3(0.0, 0.0, 0.4), Color(0.28, 0.98, 1.0), 3.4, 0.30)
	_on_camera_shake(0.28, 0.16)
	_on_hitstop(0.055)
	_show_toast("LT 强行易位！已换位并倒戈 %s 直冲 Boss！" % _drone_label(target.kind), Color(1.0, 0.90, 0.28))
	return true


func deflect_drone_emergency(drone: TurretDrone, from_pos: Vector3, aim_dir: Vector3) -> void:
	if not is_instance_valid(drone) or drone.is_friendly:
		return
	deflect_count += 1
	var goal_xy: Vector2 = _get_boss_socket_target()
	var d_xy := Vector2(drone.global_position.x, drone.global_position.y)
	var to_boss := (goal_xy - d_xy).normalized()
	if to_boss.length_squared() < 0.01:
		to_boss = Vector2(aim_dir.x, aim_dir.y).normalized()
	if to_boss.length_squared() < 0.01:
		to_boss = Vector2(signf(drone.global_position.x - from_pos.x), 0.15).normalized()
	drone.trigger_deflect_glance(to_boss * DEFLECTED_SPEED)
	if audio_chime != null:
		audio_chime.play_guard_break_clack()
	_show_toast("B+LB 应急拍飞（偏闷铁响，擦中仅 5 HP！靠近敲 [Y] 改道 12~20 HP！）", Color(0.95, 0.78, 0.46))


func on_drone_whip_pogo(_drone: TurretDrone, _hit_dir: Vector3) -> void:
	if audio_chime != null:
		audio_chime.play_iron_clang()


## ── 8. 机偶物理推进 / 弹墙 1 次 / 撞击 Boss 结算 ──
func _tick_drones(delta: float) -> void:
	var boss_xy: Vector2 = _get_boss_socket_target()
	var i: int = active_drones.size() - 1
	while i >= 0:
		var d: TurretDrone = active_drones[i]
		if not is_instance_valid(d):
			active_drones.remove_at(i)
			i -= 1
			continue

		d.update_visuals(delta)
		if d.state == TurretDrone.State.BOW_RETIRED:
			i -= 1
			continue
		if d.state == TurretDrone.State.OVERHEAT:
			d.state_timer -= delta
			if d.state_timer <= 0.0:
				d.queue_free()
				active_drones.remove_at(i)
			i -= 1
			continue

		d.life_timer -= delta
		if d.life_timer <= 0.0:
			d.queue_free()
			active_drones.remove_at(i)
			i -= 1
			continue

		if d.state == TurretDrone.State.TELEGRAPH:
			d.state_timer -= delta
			if d.state_timer <= 0.0:
				d.state = TurretDrone.State.ACTIVE
			i -= 1
			continue

		if d.state == TurretDrone.State.FRIENDLY_DASH:
			d.friendly_age += delta
			if d.kind == TurretDrone.Kind.HOPPER_HAMMER:
				# 抛物高弧重力推进
				d.vel.y -= _effective_hopper_gravity() * delta
				d.global_position.x += d.vel.x * delta
				d.global_position.y += d.vel.y * delta
			else:
				# 直线穿心追踪 Boss 当前卡位槽（保证 100% 命中！）
				var cur := Vector2(d.global_position.x, d.global_position.y)
				var to_boss := boss_xy - cur
				if to_boss.length_squared() > 0.01:
					var desired_v := to_boss.normalized() * maxf(FRIENDLY_SPEED, d.vel.length())
					d.vel = d.vel.lerp(desired_v, minf(1.0, delta * 9.0))
				d.global_position.x += d.vel.x * delta
				d.global_position.y += d.vel.y * delta
			d.global_position.z = 0.0
			if _check_drone_hit_boss(d):
				i -= 1
				continue
			if d.global_position.y < -1.0 or absf(d.global_position.x) > 18.5 or d.global_position.y > 19.0:
				d.trigger_overheat()
			i -= 1
			continue

		if d.state == TurretDrone.State.DEFLECTED:
			d.global_position.x += d.vel.x * delta
			d.global_position.y += d.vel.y * delta
			d.global_position.z = 0.0
			if _check_drone_hit_boss(d):
				i -= 1
				continue
			if absf(d.global_position.x) > 16.4 or d.global_position.y < 0.7 or d.global_position.y > 17.4:
				d.trigger_overheat()
			i -= 1
			continue

		# 敌对运行态（ACTIVE）
		match d.kind:
			TurretDrone.Kind.RAIL_CAR:
				d.global_position.x += d.vel.x * delta
				d.global_position.y = RAIL_LANE_Y
				if absf(d.global_position.x) > 16.3:
					d.queue_free()
					active_drones.remove_at(i)
					i -= 1
					continue
			TurretDrone.Kind.SAW_DRONE:
				d.global_position.x += d.vel.x * delta
				d.global_position.y += d.vel.y * delta
				var bounced: bool = false
				if d.global_position.y >= 17.1 and d.vel.y > 0.0:
					if d.bounces_left > 0:
						d.bounces_left -= 1
						d.global_position.y = 17.1
						d.vel.y = -d.vel.y
						bounced = true
					else:
						d.queue_free()
						active_drones.remove_at(i)
						i -= 1
						continue
				elif absf(d.global_position.x) >= 16.1 and signf(d.vel.x) == signf(d.global_position.x):
					if d.bounces_left > 0:
						d.bounces_left -= 1
						d.global_position.x = signf(d.global_position.x) * 16.1
						d.vel.x = -d.vel.x
						bounced = true
					else:
						d.queue_free()
						active_drones.remove_at(i)
						i -= 1
						continue
				elif d.global_position.y <= 0.65:
					d.queue_free()
					active_drones.remove_at(i)
					i -= 1
					continue
				if bounced and audio_chime != null:
					audio_chime.play_bounce_boing()
			TurretDrone.Kind.HOPPER_HAMMER:
				d.vel.y -= _effective_hopper_gravity() * delta
				d.global_position.x += d.vel.x * delta
				d.global_position.y += d.vel.y * delta
				if d.global_position.y <= 1.0 and d.vel.y < 0.0:
					d.global_position.y = 1.0
					d.queue_free()
					active_drones.remove_at(i)
					i -= 1
					continue
		d.global_position.z = 0.0

		# 敌对机偶碰触玩家（演示车 0 伤，正式车受 hijack_invuln_timer 0.15s 严格保护！）
		if (not d.is_demo) and hijack_invuln_timer <= 0.0 and player != null and player.current_state != EevoPlayer.MoveState.RESPAWN and player._invuln_timer <= 0.0:
			var dist_p: float = Vector2(d.global_position.x - player.global_position.x, d.global_position.y - player.global_position.y).length()
			if dist_p <= 1.02 and player._parry_window_timer <= 0.0:
				var kx: float = signf(player.global_position.x - d.global_position.x)
				if absf(kx) < 0.1:
					kx = -1.0
				player.take_damage(1, Vector3(kx, 0.45, 0.0), &"turret_drone")
		i -= 1


func _check_drone_hit_boss(d: TurretDrone) -> bool:
	if d.has_hit_boss or boss == null or bool(boss.get("is_defeated")):
		return false
	var b_center: Vector3 = boss.call("get_hit_center") as Vector3
	var dx: float = absf(d.global_position.x - b_center.x)
	var dy: float = absf(d.global_position.y - b_center.y)
	if dx > 2.25 or dy > 2.45:
		return false

	d.has_hit_boss = true
	if d.state == TurretDrone.State.DEFLECTED:
		boss.call("apply_drone_impact", BossTurretScript.DEFLECT_GLANCE_DMG, &"deflect_glance", false, false)
		d.trigger_overheat()
		return true

	# 友方改写机偶命中！检查 0.9s 十字交叉双撞击（两条不同轨迹！）
	var is_cross: bool = (
		cross_window_timer > 0.0
		and last_drone_hit_kind != &""
		and last_drone_hit_kind != d.kind_name
	)
	if is_cross:
		cross_hit_count += 1
		last_cross_damage = BossTurretScript.CROSS_HIT_DMG
		cross_window_timer = 0.0
		last_drone_hit_kind = &""
		boss.call("apply_drone_impact", BossTurretScript.CROSS_HIT_DMG, d.kind_name, true, true)
		_spawn_golden_cross_impact_vfx(b_center)
		_show_toast("★ 十字交叉双撞击！！-%d HP & 衡冠 4.0s 敞核狂暴！！" % BossTurretScript.CROSS_HIT_DMG, Color(1.0, 0.92, 0.22))
	else:
		var dmg: int = BossTurretScript.HIJACK_HOPPER_DMG if d.kind == TurretDrone.Kind.HOPPER_HAMMER else BossTurretScript.HIJACK_RAIL_SAW_DMG
		cross_window_timer = CROSS_HIT_WINDOW
		last_drone_hit_kind = d.kind_name
		boss.call("apply_drone_impact", dmg, d.kind_name, false, true)
		_spawn_burst_ring(b_center + Vector3(0.0, 0.0, 0.55), Color(0.28, 0.98, 1.0), 4.0, 0.34)
		_show_toast("改写命中 -%d HP！%.1fs 内再敲不同类型可炸 20 HP！" % [dmg, CROSS_HIT_WINDOW], Color(0.32, 0.98, 1.0))

	d.trigger_overheat()
	return true


## 防止高速 D-60 吞弹反吐隧道穿透远端机偶铜铃
func _check_swallow_remote_bell_hits() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if not (node is EnemyProjectile) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var proj := node as EnemyProjectile
		if not proj.is_player_reflected or proj.hit_source != &"swallow_shot":
			continue
		for d in active_drones:
			if not is_instance_valid(d) or d.is_friendly or d.state == TurretDrone.State.OVERHEAT or d.state == TurretDrone.State.BOW_RETIRED:
				continue
			var dist: float = Vector2(proj.global_position.x - d.global_position.x, proj.global_position.y - d.global_position.y).length()
			if dist <= SWALLOW_REMOTE_FLIP_RADIUS:
				hijack_drone(d, &"swallow_remote")
				proj.queue_free()
				break


func _on_boss_reclaim_pulse(origin: Vector3) -> void:
	_spawn_burst_ring(origin + Vector3(0.0, 0.0, 0.5), Color(1.0, 0.52, 0.16), 11.5, 0.52)
	for d in active_drones:
		if not is_instance_valid(d) or not d.is_friendly or d.state != TurretDrone.State.FRIENDLY_DASH:
			continue
		# 回收慢速/刚启动且尚未贴近冲穿 Boss 的友方机偶
		if d.vel.length() < RECLAIM_SAFE_SPEED or d.friendly_age < RECLAIM_GRACE_AGE:
			reclaimed_count += 1
			var away_x: float = signf(d.global_position.x - origin.x)
			if absf(away_x) < 0.1:
				away_x = -1.0
			var spd: float = 9.5 if d.kind == TurretDrone.Kind.RAIL_CAR else 10.2
			var nv := Vector2(away_x * spd, 0.0 if d.kind == TurretDrone.Kind.RAIL_CAR else 6.0)
			d.reclaim_to_enemy(nv)
			_show_toast("衡冠回收脉冲夺回了一台慢速机偶！", Color(1.0, 0.58, 0.22))


func _has_active_friendly_drone() -> bool:
	for d in active_drones:
		if is_instance_valid(d) and d.is_friendly and d.state == TurretDrone.State.FRIENDLY_DASH:
			return true
	return false


func _get_boss_socket_target() -> Vector2:
	if boss != null:
		var c: Vector3 = boss.call("get_hit_center") as Vector3
		return Vector2(c.x, c.y)
	return Vector2(SOCKET_XS[2], 1.95)


func _update_best_swap_drone() -> void:
	var best: TurretDrone = null
	var best_score: float = -999.0
	for d in active_drones:
		if not is_instance_valid(d) or d.is_friendly or d.state == TurretDrone.State.OVERHEAT or d.state == TurretDrone.State.BOW_RETIRED:
			continue
		var score: float = 0.0
		if d.kind == TurretDrone.Kind.HOPPER_HAMMER:
			score += 25.0 # 14 HP 灌顶优先
		if cross_window_timer > 0.0 and last_drone_hit_kind != &"" and last_drone_hit_kind != d.kind_name:
			score += 60.0 # 能直接凑成 20 HP 十字交叉双撞击最高优先！
		var dist_p: float = Vector2(d.global_position.x - player.global_position.x, d.global_position.y - player.global_position.y).length() if player != null else 0.0
		score += dist_p * 0.45 # 优先锁定较远的机偶发挥 LT 换位价值
		if score > best_score:
			best_score = score
			best = d
	best_swap_drone = best


func _update_swap_bracket_visual() -> void:
	if _swap_bracket == null:
		return
	var show_b: bool = best_swap_drone != null and is_instance_valid(best_swap_drone) and boss != null and not bool(boss.get("is_defeated"))
	_swap_bracket.visible = show_b
	if not show_b:
		return
	_swap_bracket.global_position = Vector3(best_swap_drone.global_position.x, best_swap_drone.global_position.y, 0.0)
	var ready: bool = player != null and player.overcharge_energy >= 100.0 - 0.001
	var pulse: float = 1.0 + (0.12 if ready else 0.04) * sin(_anim_time * 12.0)
	_swap_bracket.scale = Vector3(pulse, pulse, 1.0)
	if _swap_bracket_mat != null:
		_swap_bracket_mat.albedo_color = Color(1.0, 0.90, 0.28, 0.98) if ready else Color(0.32, 0.96, 1.0, 0.34)


## ── 9. 视觉特效（最多 2 条预瞄带 / 压暗 35% / 金色大 X 爆闪 / 暖灯鞠躬彩蛋）──
func _update_preaim_bands(delta: float) -> void:
	_red_band_timer = maxf(0.0, _red_band_timer - delta)
	_cyan_band_timer = maxf(0.0, _cyan_band_timer - delta)

	var b_state: int = int(boss.get("state")) if boss != null else 0
	var show_red: bool = (_red_band_timer > 0.0) or (b_state == BossTurretScript.BossState.TELEGRAPH_RAIL)
	var show_cyan: bool = (_cyan_band_timer > 0.0) or (b_state == BossTurretScript.BossState.TELEGRAPH_SAW)

	if _red_band != null:
		_red_band.visible = show_red
		if show_red and _red_band_mat != null:
			_red_band_mat.albedo_color.a = 0.44 + 0.24 * sin(_anim_time * 24.0)
	if _cyan_band_a != null and _cyan_band_b != null:
		if b_state == BossTurretScript.BossState.TELEGRAPH_SAW and _cyan_band_timer <= 0.05:
			var px: float = player.global_position.x if player != null else -10.0
			var from_r: bool = px < 2.0
			_position_cyan_diagonal_band(Vector2(14.2 if from_r else -14.2, 8.2), Vector2(-1.0 if from_r else 1.0, 1.0).normalized())
		_cyan_band_a.visible = show_cyan
		_cyan_band_b.visible = show_cyan
		if show_cyan and _cyan_band_mat != null:
			_cyan_band_mat.albedo_color.a = 0.44 + 0.24 * sin(_anim_time * 22.0)

	active_preaim_band_count = (1 if show_red else 0) + (1 if show_cyan else 0)


func _update_backdrop_dimming(delta: float) -> void:
	var dimming: bool = active_preaim_band_count > 0 or (boss != null and bool(boss.call("is_rage_active")))
	var target_dim: float = 0.65 if dimming else 1.0 # 蓄力预瞄严格压暗 35%！
	backdrop_dim_factor = lerpf(backdrop_dim_factor, target_dim, minf(1.0, delta * 8.0))
	if _backdrop_mat != null:
		_backdrop_mat.albedo_color = _base_backdrop_color * backdrop_dim_factor
	if hall_light != null:
		hall_light.light_energy = _base_light_energy * backdrop_dim_factor
	if world_env != null and world_env.environment != null:
		world_env.environment.ambient_light_energy = _base_ambient_energy * backdrop_dim_factor


func _update_socket_glows() -> void:
	var cur_idx: int = int(boss.get("socket_idx")) if boss != null else 2
	for i in range(_socket_mats.size()):
		if i == cur_idx:
			_socket_mats[i].emission_energy_multiplier = 2.4 + 0.5 * sin(_anim_time * 8.0)
			_socket_mats[i].emission = Color(1.0, 0.86, 0.28)
		else:
			_socket_mats[i].emission_energy_multiplier = 0.35
			_socket_mats[i].emission = Color(0.84, 0.62, 0.22)


func _spawn_golden_cross_impact_vfx(center: Vector3) -> void:
	_spawn_burst_ring(center + Vector3(0.0, 0.0, 0.6), Color(1.0, 0.90, 0.24), 6.2, 0.42)
	_spawn_burst_ring(center + Vector3(0.0, 0.0, 0.65), Color(0.32, 0.98, 1.0), 4.8, 0.34)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.94, 0.34, 0.98)
	var bar_m := BoxMesh.new()
	bar_m.size = Vector3(11.0, 0.72, 0.14)
	var holder := Node3D.new()
	holder.top_level = true
	parts_root.add_child(holder)
	holder.global_position = Vector3(center.x, center.y, 0.75)
	for ang in [PI * 0.25, -PI * 0.25]:
		var b := MeshInstance3D.new()
		b.mesh = bar_m
		b.rotation = Vector3(0.0, 0.0, ang)
		b.set_surface_override_material(0, mat)
		holder.add_child(b)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(holder, "scale", Vector3(1.35, 1.35, 1.0), 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.38)
	tw.chain().tween_callback(holder.queue_free)


func _spawn_burst_ring(pos: Vector3, color: Color, target_scale: float, duration: float) -> void:
	var ring := MeshInstance3D.new()
	ring.top_level = true
	var torus := TorusMesh.new()
	torus.inner_radius = 0.80
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 10
	ring.mesh = torus
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.94)
	ring.set_surface_override_material(0, mat)
	parts_root.add_child(ring)
	ring.global_position = pos
	ring.scale = Vector3(0.35, 0.35, 0.35)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(target_scale, target_scale, target_scale), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(ring.queue_free)


func _on_boss_defeated() -> void:
	for d in active_drones:
		if is_instance_valid(d):
			d.queue_free()
	active_drones.clear()
	_red_band_timer = 0.0
	_cyan_band_timer = 0.0
	if not _defeat_lineup_spawned:
		_defeat_lineup_spawned = true
		var bx: float = boss.global_position.x if boss != null else 3.0
		var kinds: Array[TurretDrone.Kind] = [TurretDrone.Kind.RAIL_CAR, TurretDrone.Kind.SAW_DRONE, TurretDrone.Kind.HOPPER_HAMMER]
		var offsets: Array[float] = [-6.2, -3.9, 3.9]
		for i in range(kinds.size()):
			var d := TurretDrone.new()
			parts_root.add_child(d)
			d.setup(self, kinds[i], Vector3(clampf(bx + offsets[i], -14.0, 14.0), 1.0, 0.0), Vector2.ZERO, 0.0)
			d.set_bow_retired()
			_defeat_rigs.append(d)
	_refresh_boss_hud()
	_show_toast("✓ 胜利！衡冠龙门机与三台检具整齐鞠躬，降为暖黄工作台灯（按 R 再战）", Color(1.0, 0.90, 0.56))


## ── 10. 重置 / 信号回调 / HUD ──
func reset_fight() -> void:
	_hitstop_end_usec = 0
	_pending_restore_oc = -1.0
	_lt_consumed_this_frame = false
	Engine.time_scale = 1.0

	for d in active_drones:
		if is_instance_valid(d):
			d.queue_free()
	active_drones.clear()
	for r in _defeat_rigs:
		if is_instance_valid(r):
			r.queue_free()
	_defeat_rigs.clear()
	_defeat_lineup_spawned = false
	for p in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(p):
			p.queue_free()

	cross_window_timer = 0.0
	last_drone_hit_kind = &""
	hijack_invuln_timer = 0.0
	hijack_count = 0
	remote_flip_count = 0
	lt_swap_count = 0
	deflect_count = 0
	cross_hit_count = 0
	reclaimed_count = 0
	spawn_rail_count = 0
	spawn_saw_count = 0
	spawn_hopper_count = 0
	last_cross_damage = 0
	best_swap_drone = null
	_red_band_timer = 0.0
	_cyan_band_timer = 0.0
	backdrop_dim_factor = 1.0
	active_preaim_band_count = 0
	opening_demo_active = false
	opening_demo_timer = 0.0

	if player != null:
		player.reset_for_playground(PLAYER_START_POS)
		player.collision_mask = 1
	if boss != null:
		boss.call("force_retry_reset")

	_update_socket_glows()
	_refresh_player_hud()
	_refresh_boss_hud()
	_refresh_primary_hint_banner()
	_show_toast("已重置！衡冠龙门机 104 HP · 贴近小机器按 [Y] 敲铃反砸 12~20 HP！", Color(0.46, 0.96, 1.0))


func _on_player_state_feedback(message: String, color: Color) -> void:
	if _lt_consumed_this_frame and message.contains("需要至少 1 格爆槽"):
		return
	_show_toast(message, color)


func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(_new_phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_socket_changed(_idx: int) -> void:
	_update_socket_glows()


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if player != null and player.has_swallowed_projectile:
		return
	_hitstop_end_usec = Time.get_ticks_usec() + int(roundf(duration * 1000000.0))
	Engine.time_scale = 0.08


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(0.96, 0.90, 0.80, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.68, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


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


func _build_hp_pips() -> void:
	if hp_row == null:
		return
	for child in hp_row.get_children():
		child.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 13)
		pip.color = Color(0.92, 0.35, 0.26)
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
		overcharge_text.text = "爆槽 %.1f / %d (LT 易位)" % [player.overcharge_energy / 100.0, player.overcharge_max]
	if state_label != null:
		state_label.text = "状态：" + player.get_state_label_text()


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	var cur_hp: int = int(boss.get("hp"))
	var max_hp_v: int = int(boss.get("max_hp"))
	var ph: int = int(boss.get("phase"))
	var defeated: bool = bool(boss.get("is_defeated"))
	var rage_on: bool = bool(boss.call("is_rage_active"))
	var sock_i: int = int(boss.get("socket_idx"))

	if boss_hp_bar != null:
		boss_hp_bar.max_value = max_hp_v
		boss_hp_bar.value = cur_hp
	if boss_hp_text != null:
		boss_hp_text.text = "%d / %d" % [cur_hp, max_hp_v]
	if boss_phase_label != null:
		if defeated:
			boss_phase_label.text = "✓ 暖灯鞠躬安息"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
		elif rage_on:
			boss_phase_label.text = "狂暴敞核 · %.1fs" % maxf(0.0, float(boss.get("rage_timer")))
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.16))
		elif ph == 2:
			boss_phase_label.text = "P2 · 交叉超频"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.50, 0.24))
		else:
			boss_phase_label.text = "P1 · 双轨校准坞"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.34))
	if socket_status_label != null:
		socket_status_label.text = "卡位槽 #%d/4 · 在场机偶 %d" % [sock_i + 1, _count_live_unretired_drones()]
	if cross_status_label != null:
		if cross_window_timer > 0.0:
			cross_status_label.text = "双撞窗 %.2fs！再敲另一类炸 20 HP!" % cross_window_timer
			cross_status_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.24))
		else:
			cross_status_label.text = "双撞窗口：%.1fs (已炸 %d)" % [CROSS_HIT_WINDOW, cross_hit_count]
			cross_status_label.add_theme_color_override("font_color", Color(0.46, 0.94, 1.0))
	if boss_state_label != null:
		boss_state_label.text = String(boss.call("get_state_display_text"))
	if retry_button != null:
		retry_button.text = "R 秒重打 (%d/%d)" % [cur_hp, max_hp_v]


## ── 11. 开场无害演示 / 动态 [Y] 头顶提示 / 置顶主反击提示 / D-85·D-92 生态接口 ──
func start_opening_demo() -> void:
	if opening_demo_completed or boss == null or bool(boss.get("is_defeated")):
		return
	opening_demo_active = true
	opening_demo_timer = OPENING_DEMO_DURATION
	var demo := TurretDrone.new()
	demo.name = "OpeningDemoRailCar"
	demo.is_demo = true
	parts_root.add_child(demo)
	# 从右侧慢速驶过的无害演示车（撞玩家 0 伤），直接教“靠近按 [Y] 敲铃掉头撞 Boss！”
	demo.setup(self, TurretDrone.Kind.RAIL_CAR, Vector3(-1.5, RAIL_LANE_Y, 0.0), Vector2(-4.2, 0.0), 0.25)
	if _sys_font != null and demo.prompt_label != null:
		demo.prompt_label.font = _sys_font
	active_drones.append(demo)
	_red_band_timer = 1.6


func _update_drone_y_prompts() -> void:
	if opening_demo_active:
		opening_demo_timer = maxf(0.0, opening_demo_timer - get_physics_process_delta_time())
		if opening_demo_timer <= 0.0:
			opening_demo_active = false
			opening_demo_completed = true
	if player == null:
		return
	var p_xy := Vector2(player.global_position.x, player.global_position.y)
	for d in active_drones:
		if not is_instance_valid(d) or d.prompt_label == null:
			continue
		if _sys_font != null and d.prompt_label.font == null:
			d.prompt_label.font = _sys_font
		if d.is_friendly or d.state == TurretDrone.State.OVERHEAT or d.state == TurretDrone.State.BOW_RETIRED:
			d.prompt_label.visible = false
			continue
		var dist: float = p_xy.distance_to(Vector2(d.global_position.x, d.global_position.y))
		var is_cross_candidate: bool = (cross_window_timer > 0.0 and last_drone_hit_kind != &"" and last_drone_hit_kind != d.kind_name)
		var dmg_txt: String = "14" if d.kind == TurretDrone.Kind.HOPPER_HAMMER else "12"
		if d.is_demo:
			d.prompt_label.visible = true
			d.prompt_label.text = "[Y] 敲铃演示! (0伤)"
			d.prompt_label.modulate = Color(1.0, 0.92, 0.28)
			var pulse_d: float = 1.15 + 0.14 * sin(_anim_time * 12.0)
			d.prompt_label.scale = Vector3.ONE * pulse_d
		elif dist <= HIJACK_RADIUS:
			d.prompt_label.visible = true
			if is_cross_candidate:
				d.prompt_label.text = "[Y] 异轨双撞 20!!"
				d.prompt_label.modulate = Color(1.0, 0.92, 0.20)
				d.prompt_label.scale = Vector3.ONE * (1.22 + 0.14 * sin(_anim_time * 18.0))
			else:
				d.prompt_label.text = "[Y] 敲铃反砸 %s!" % dmg_txt
				d.prompt_label.modulate = Color(0.42, 0.98, 1.0)
				d.prompt_label.scale = Vector3.ONE * (1.05 + 0.08 * sin(_anim_time * 12.0))
		else:
			d.prompt_label.visible = true
			d.prompt_label.text = "黄铜铃 [Y]"
			d.prompt_label.modulate = Color(0.95, 0.80, 0.34, 0.65)
			d.prompt_label.scale = Vector3.ONE * 0.72


func _refresh_primary_hint_banner() -> void:
	if primary_hint_label == null or boss == null:
		return
	if bool(boss.get("is_defeated")):
		primary_hint_label.text = "✓ 已击败衡冠龙门机！按 [R] 重新挑战"
		primary_hint_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.52))
	elif opening_demo_active:
		primary_hint_label.text = "演示：别硬砍 Boss！靠近红车按 [Y] 敲响铜铃 → 让它掉头砸 Boss (0伤教学)"
		primary_hint_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.28))
	elif cross_window_timer > 0.0:
		primary_hint_label.text = "★ 快！%.1fs 内再按 [Y] 敲另一类小机器 → 炸 20 HP 十字双撞！" % cross_window_timer
		primary_hint_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.20))
	elif bool(boss.call("is_rage_active")):
		primary_hint_label.text = "🔥 胸核敞开！躲红激光，贴身 [X/J] 猛砍胸核 (3 HP/刀)！"
		primary_hint_label.add_theme_color_override("font_color", Color(1.0, 0.44, 0.22))
	elif not get_tree().get_nodes_in_group(&"enemy_projectiles").is_empty():
		primary_hint_label.text = "● 蓝球来了：单按 [LB] 吞弹进时停 → 瞄准远处小机器隔空敲铃！"
		primary_hint_label.add_theme_color_override("font_color", Color(0.46, 0.98, 1.0))
	elif player != null and player.overcharge_energy >= 100.0 - 0.001 and best_swap_drone != null:
		primary_hint_label.text = "⚡ 爆槽已满：按 [LT] 和亮框小机器换位并直接策反撞 Boss！"
		primary_hint_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.30))
	else:
		primary_hint_label.text = "最优先反击：靠近小机器按 [Y] 敲铃反砸 (12~14 HP) · 不同类型连撞 20 HP！"
		primary_hint_label.add_theme_color_override("font_color", Color(0.56, 0.96, 1.0))


func _effective_hopper_gravity() -> float:
	return maxf(2.4, HOPPER_GRAVITY * maxf(0.1, chamber_gravity_g))


## D-85 / D-92 生态兼容接口：支持多周目把本舱室挪入低重力/失重区
func set_chamber_gravity(g_ratio: float) -> void:
	chamber_gravity_g = clampf(g_ratio, 0.0, 2.0)
	if player != null:
		if player.has_method("set_gravity_scale"):
			player.call("set_gravity_scale", chamber_gravity_g)
		elif "gravity_scale" in player:
			player.set("gravity_scale", chamber_gravity_g)


## D-85 / D-92 生态兼容接口：支持多周目把本舱室抽真空
func set_vacuum_mode(enabled: bool) -> void:
	in_vacuum_mode = enabled
	if player != null:
		if player.has_method("set_vacuum_mode"):
			player.call("set_vacuum_mode", enabled)
		elif "in_vacuum" in player:
			player.set("in_vacuum", enabled)


func _drone_label(k: TurretDrone.Kind) -> String:
	match k:
		TurretDrone.Kind.RAIL_CAR:
			return "横冲撞车"
		TurretDrone.Kind.SAW_DRONE:
			return "弹墙圆锯"
		TurretDrone.Kind.HOPPER_HAMMER:
			return "跳砸铁锤"
	return "小机器"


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
