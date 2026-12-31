extends Node3D

## Track B 原型总控脚本：
## 1. Bay 1：增压有空气 ↔ 真空双态大风扇（开伞乘风 vs 真空零升力下坠）
## 2. Bay 2：失压通风口（LB / L 黑铁球堵口憋压 0%->100%，松手发射冲天）
## 3. Bay 3：船体破口漏气、红围巾风向指示箭头、双面防爆气密门（D-05 永不反锁）与 D-26 太空硬边界

@onready var player: EevoPlayer = $EevoPlayer
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime

@onready var bay1_zone: AirZone = $Zones/Bay1Zone
@onready var bay2_zone: AirZone = $Zones/Bay2Zone
@onready var bay3_zone: AirZone = $Zones/Bay3Zone
@onready var air_fan: AirFan = $Interactables/AirFan
@onready var air_vent: AirVent = $Interactables/AirVent
@onready var blast_door: BlastDoor = $Interactables/BlastDoor
@onready var airlock_switch_area: Area3D = $Interactables/AirlockSwitchArea
@onready var vent_switch_area: Area3D = $Interactables/VentSwitchArea
@onready var breach_trigger_area: Area3D = $Interactables/BreachTriggerArea

@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_panel: PanelContainer = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBorder
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBorder/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/OverchargeRow/Slots
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeRow/OverchargeText
@onready var star_label: Label = $HUD/TopLeft/Panel/VBox/MetaRow/StarLabel
@onready var atmo_label: Label = $HUD/TopLeft/Panel/VBox/AtmoLabel
@onready var vent_label: Label = $HUD/TopLeft/Panel/VBox/VentRow/VentLabel
@onready var vent_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/VentRow/VentBar
@onready var door_label: Label = $HUD/TopLeft/Panel/VBox/DoorLabel
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var prompt_label: Label = $HUD/TopLeft/Panel/VBox/PromptLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

var breach_active: bool = false
var _breach_auto_triggered: bool = false
var _start_spawn: Vector3 = Vector3(-21.5, 1.0, 0.0)
var _collected_stars: Dictionary = {}
var _total_stars: int = 0
var _toast_timer: float = 0.0
var _quit_confirm_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.15
var _near_airlock_switch: bool = false
var _near_vent_switch: bool = false
var _hp_pips: Array[ColorRect] = []
var _airlock_beacon_mat: StandardMaterial3D = null
var _vent_switch_beacon_mat: StandardMaterial3D = null
var _scarf_arrow_root: Node3D = null
var _breach_stream_ribbons: Array[Dictionary] = []
var _time: float = 0.0
var _energy_border_normal: StyleBoxFlat
var _energy_border_power: StyleBoxFlat
var _energy_border_exhausted: StyleBoxFlat


func _ready() -> void:
	_apply_cjk_system_font()
	_start_spawn = player.global_position
	player.audio_chime = audio_chime

	# 连接主角信号
	player.stats_changed.connect(_refresh_hud)
	player.state_feedback.connect(_show_toast)
	player.camera_shake_requested.connect(_on_camera_shake)
	player.respawn_flash_requested.connect(_on_respawn_flash)

	# 准备能量条边框样式
	_energy_border_normal = StyleBoxFlat.new()
	_energy_border_normal.bg_color = Color(0.06, 0.10, 0.16, 0.9)
	_energy_border_normal.border_width_left = 2
	_energy_border_normal.border_width_top = 2
	_energy_border_normal.border_width_right = 2
	_energy_border_normal.border_width_bottom = 2
	_energy_border_normal.border_color = Color(0.32, 0.62, 0.72, 0.85)
	_energy_border_normal.corner_radius_top_left = 4
	_energy_border_normal.corner_radius_top_right = 4
	_energy_border_normal.corner_radius_bottom_right = 4
	_energy_border_normal.corner_radius_bottom_left = 4

	_energy_border_power = _energy_border_normal.duplicate() as StyleBoxFlat
	_energy_border_power.border_color = Color(1.0, 0.84, 0.24, 1.0)
	_energy_border_power.border_width_left = 3
	_energy_border_power.border_width_top = 3
	_energy_border_power.border_width_right = 3
	_energy_border_power.border_width_bottom = 3

	_energy_border_exhausted = _energy_border_normal.duplicate() as StyleBoxFlat
	_energy_border_exhausted.border_color = Color(0.92, 0.34, 0.28, 0.95)
	_energy_border_exhausted.border_width_left = 3
	_energy_border_exhausted.border_width_top = 3
	_energy_border_exhausted.border_width_right = 3
	_energy_border_exhausted.border_width_bottom = 3

	_build_hp_pips()

	# 绑定闸门与开关信号
	var airlock_beacon := get_node_or_null("Interactables/AirlockSwitchArea/Visual/Beacon") as MeshInstance3D
	if airlock_beacon != null:
		_airlock_beacon_mat = airlock_beacon.get_surface_override_material(0) as StandardMaterial3D
	var vent_beacon := get_node_or_null("Interactables/VentSwitchArea/Visual/Beacon") as MeshInstance3D
	if vent_beacon != null:
		_vent_switch_beacon_mat = vent_beacon.get_surface_override_material(0) as StandardMaterial3D

	if airlock_switch_area != null:
		airlock_switch_area.body_entered.connect(func(b: Node3D) -> void:
			if b.is_in_group(&"player"):
				_near_airlock_switch = true
		)
		airlock_switch_area.body_exited.connect(func(b: Node3D) -> void:
			if b.is_in_group(&"player"):
				_near_airlock_switch = false
		)

	if vent_switch_area != null:
		vent_switch_area.body_entered.connect(func(b: Node3D) -> void:
			if b.is_in_group(&"player"):
				_near_vent_switch = true
		)
		vent_switch_area.body_exited.connect(func(b: Node3D) -> void:
			if b.is_in_group(&"player"):
				_near_vent_switch = false
		)

	if breach_trigger_area != null:
		breach_trigger_area.body_entered.connect(_on_breach_trigger_entered)

	if air_fan != null and bay1_zone != null:
		air_fan.set_air_zone(bay1_zone)

	if air_vent != null:
		air_vent.pressure_changed.connect(func(_p: float, _plugged: bool) -> void: _refresh_hud())
		air_vent.vent_launched.connect(func(_v: float) -> void:
			if audio_chime != null:
				audio_chime.play_bounce_boing()
		)

	if blast_door != null:
		blast_door.door_state_changed.connect(_on_blast_door_changed)

	var stars := get_tree().get_nodes_in_group(&"star_pickups")
	_total_stars = stars.size()
	for s in stars:
		var star := s as StarPickup
		if star != null:
			star.collected.connect(_on_star_collected)

	_build_breach_wind_visuals()
	_sync_atmosphere_state()
	_refresh_hud()
	_show_toast("Bay 1 默认有空气：跳进风柱按住 A/Space 乘风！按 E 或 1 切真空测试", Color(0.55, 0.90, 0.94))


func _process(delta: float) -> void:
	_time += delta
	_update_camera(delta)
	_update_breach_wind_visuals(delta)
	_refresh_hud()

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer == 0.0:
			toast_label.text = ""

	if _quit_confirm_timer > 0.0:
		_quit_confirm_timer = maxf(0.0, _quit_confirm_timer - delta)

	if Input.is_action_just_pressed(&"pause"):
		if _quit_confirm_timer > 0.0:
			get_tree().quit()
			return
		_quit_confirm_timer = 1.5
		_show_toast("1.5 秒内再按一次 Esc / Start 退出", Color(1.0, 0.82, 0.36))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			match ke.physical_keycode:
				KEY_E:
					if interact_nearest_switch():
						get_viewport().set_input_as_handled()
				KEY_1:
					toggle_bay1_air()
					get_viewport().set_input_as_handled()
				KEY_2:
					toggle_bay2_vent()
					get_viewport().set_input_as_handled()
				KEY_3:
					toggle_breach()
					get_viewport().set_input_as_handled()
				KEY_R:
					reset_chamber()
					get_viewport().set_input_as_handled()
				KEY_V:
					player.toggle_jet_mode()
					get_viewport().set_input_as_handled()
				KEY_TAB:
					player.cycle_overcharge_max()
					get_viewport().set_input_as_handled()


## 按 E 触发离主角最近的交互闸门（Bay 1 气闸 / Bay 2 通风开关 / 双面防爆门）
func interact_nearest_switch() -> bool:
	if blast_door != null and blast_door.is_player_near_either_side(player):
		var side: String = blast_door.get_nearest_side(player)
		blast_door.toggle_door()
		var side_cn: String = "左侧（舱内）" if side == "left" else "右侧（太空侧）"
		if blast_door.is_closed:
			_show_toast("防爆门已关闭（从%s开关）！阻断漏气，Bay 1/2 已复压" % side_cn, Color(0.36, 0.94, 0.66))
		else:
			_show_toast("防爆门已开启（从%s开关）！可自由进出外侧真空区" % side_cn, Color(1.0, 0.72, 0.32))
		return true

	if _is_near_airlock_switch():
		toggle_bay1_air()
		return true

	if _is_near_vent_switch():
		toggle_bay2_vent()
		return true

	return false


func toggle_bay1_air() -> void:
	set_bay1_pressurized(not bay1_zone.base_pressurized)


func set_bay1_pressurized(pressurized: bool) -> void:
	if bay1_zone == null:
		return
	bay1_zone.set_pressurized(pressurized)
	_sync_atmosphere_state()
	if bay1_zone.is_air_present():
		_show_toast("Bay 1 增压开启：风扇强力吹风，开伞可乘风上升", Color(0.45, 0.92, 0.96))
	elif breach_active and not blast_door.is_closed:
		_show_toast("船体正在破损漏气！请先关闭防爆门才能复压 Bay 1", Color(1.0, 0.45, 0.32))
	else:
		_show_toast("Bay 1 已抽成真空：风扇空转零风力，开伞零升力直接下坠！", Color(0.62, 0.74, 0.94))


func toggle_bay2_vent() -> void:
	if air_vent == null:
		return
	air_vent.set_depressurized(not air_vent.is_depressurized)
	if air_vent.is_depressurized:
		_show_toast("Bay 2 通风口失压喷气！用 LB / L 黑铁球堵口憋压，松手冲天", Color(0.55, 0.92, 0.96))
	else:
		_show_toast("Bay 2 通风口已密封止流", Color(0.76, 0.84, 0.92))
	_refresh_beacons()
	_refresh_hud()


func trigger_breach() -> void:
	if breach_active:
		return
	breach_active = true
	_breach_auto_triggered = true
	_sync_atmosphere_state()
	_on_camera_shake(0.32, 0.30)
	if audio_chime != null:
		audio_chime.play_brittle_shatter()
	_show_toast("⚠ 警报！右侧船体破损漏气！开伞会被吸走，快关上双面防爆门！", Color(1.0, 0.40, 0.26))


func toggle_breach() -> void:
	if breach_active:
		breach_active = false
		_sync_atmosphere_state()
		_show_toast("已手动关闭破口警报（恢复舱室常态）", Color(0.52, 0.90, 0.92))
	else:
		trigger_breach()


func reset_chamber() -> void:
	breach_active = false
	_breach_auto_triggered = false
	if blast_door != null:
		blast_door.set_closed(false, true)
	if bay1_zone != null:
		bay1_zone.set_pressurized(true)
	if bay2_zone != null:
		bay2_zone.set_pressurized(true)
	if air_vent != null:
		air_vent.reset_vent(true)
	_sync_atmosphere_state()
	player.reset_for_playground(_start_spawn)
	_show_toast("已重置测试场：Bay 1 增压有风 · Bay 2 失压通风 · 防爆门开启", Color(0.55, 0.90, 0.92))


func _on_blast_door_changed(is_closed: bool) -> void:
	if is_closed and breach_active:
		# D-20 ⑤：关上防爆门阻断漏气后，立刻为 Bay 1 与 Bay 2 复压
		if bay1_zone != null:
			bay1_zone.set_pressurized(true)
		if bay2_zone != null:
			bay2_zone.set_pressurized(true)
		if air_vent != null:
			air_vent.set_depressurized(false)
	elif not is_closed and breach_active:
		if air_vent != null:
			air_vent.set_depressurized(true)
	_sync_atmosphere_state()
	_refresh_hud()


func _sync_atmosphere_state() -> void:
	var door_sealed: bool = blast_door != null and blast_door.is_closed
	var leaking_inside: bool = breach_active and not door_sealed

	if bay1_zone != null:
		bay1_zone.set_breach_leaking(leaking_inside)
	if bay2_zone != null:
		bay2_zone.set_breach_leaking(leaking_inside)
	if bay3_zone != null:
		bay3_zone.set_breach_leaking(leaking_inside)
	if leaking_inside and air_vent != null:
		air_vent.set_depressurized(true)
	if air_fan != null and bay1_zone != null:
		air_fan.set_has_air(bay1_zone.is_air_present())
	_refresh_beacons()


func _on_breach_trigger_entered(body: Node3D) -> void:
	if body.is_in_group(&"player") and not _breach_auto_triggered:
		trigger_breach()


func _is_near_airlock_switch() -> bool:
	if _near_airlock_switch:
		return true
	if airlock_switch_area != null and player != null:
		return player.global_position.distance_to(airlock_switch_area.global_position) <= 2.3
	return false


func _is_near_vent_switch() -> bool:
	if _near_vent_switch:
		return true
	if vent_switch_area != null and player != null:
		return player.global_position.distance_to(vent_switch_area.global_position) <= 2.3
	return false


func _refresh_beacons() -> void:
	if _airlock_beacon_mat != null and bay1_zone != null:
		var air_on: bool = bay1_zone.is_air_present()
		var col: Color = Color(0.32, 0.92, 0.96) if air_on else Color(0.42, 0.50, 0.68)
		_airlock_beacon_mat.albedo_color = col
		_airlock_beacon_mat.emission = col
	if _vent_switch_beacon_mat != null and air_vent != null:
		var vcol: Color = Color(1.0, 0.66, 0.24) if air_vent.is_depressurized else Color(0.34, 0.86, 0.66)
		_vent_switch_beacon_mat.albedo_color = vcol
		_vent_switch_beacon_mat.emission = vcol


func _update_camera(delta: float) -> void:
	var target_x: float = clampf(player.global_position.x + player.facing * 2.0, -16.5, 22.8)
	var target_y: float = clampf(player.global_position.y + 2.2, 2.2, 11.4)
	var desired := Vector3(target_x, target_y, 20.5)
	camera.position = camera.position.lerp(desired, minf(1.0, delta * 5.8))

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


## 构造并更新船体漏气时的「朱砂红围巾风向箭头」与横向急流丝带（D-20 ⑤）
func _build_breach_wind_visuals() -> void:
	var container := Node3D.new()
	container.name = "BreachWindIndicators"
	add_child(container)

	# 1. 跟随主角头顶的朱砂红围巾流线箭头（直指右侧破口 +X）
	_scarf_arrow_root = Node3D.new()
	_scarf_arrow_root.name = "PlayerScarfArrow"
	container.add_child(_scarf_arrow_root)

	var scarf_mat := StandardMaterial3D.new()
	scarf_mat.albedo_color = Color(0.92, 0.28, 0.20, 1.0)
	scarf_mat.emission_enabled = true
	scarf_mat.emission = Color(0.96, 0.30, 0.18)
	scarf_mat.emission_energy_multiplier = 1.65

	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(1.0, 0.84, 0.32, 1.0)
	gold_mat.emission_enabled = true
	gold_mat.emission = Color(1.0, 0.78, 0.24)
	gold_mat.emission_energy_multiplier = 1.8

	var shaft := MeshInstance3D.new()
	var shaft_box := BoxMesh.new()
	shaft_box.size = Vector3(1.15, 0.14, 0.10)
	shaft.mesh = shaft_box
	shaft.set_surface_override_material(0, scarf_mat)
	_scarf_arrow_root.add_child(shaft)

	var tip := MeshInstance3D.new()
	var tip_cone := CylinderMesh.new()
	tip_cone.top_radius = 0.0
	tip_cone.bottom_radius = 0.24
	tip_cone.height = 0.45
	tip.mesh = tip_cone
	tip.rotation.z = -PI * 0.5
	tip.position = Vector3(0.72, 0.0, 0.0)
	tip.set_surface_override_material(0, gold_mat)
	_scarf_arrow_root.add_child(tip)
	_scarf_arrow_root.visible = false

	# 2. 横穿三舱室指向右端破口的高速气流丝带
	var lanes_y := [1.4, 2.8, 4.1, 2.1, 3.5, 4.6, 1.8, 3.2, 4.4, 2.4, 3.8, 4.8]
	for i in range(lanes_y.size()):
		var strip := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(randf_range(1.6, 2.8), 0.07, 0.07)
		strip.mesh = box
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var is_scarf_tint: bool = (i % 3 == 0)
		var col: Color = Color(0.95, 0.38, 0.24, 0.65) if is_scarf_tint else Color(0.58, 0.92, 1.0, 0.52)
		mat.albedo_color = col
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 1.4
		strip.set_surface_override_material(0, mat)
		strip.position = Vector3(0.0, lanes_y[i], randf_range(-0.6, 0.6))
		strip.visible = false
		container.add_child(strip)
		_breach_stream_ribbons.append({
			"node": strip,
			"mat": mat,
			"phase": float(i) / float(lanes_y.size()),
			"speed": randf_range(0.32, 0.48),
		})


func _update_breach_wind_visuals(_delta: float) -> void:
	var door_sealed: bool = blast_door != null and blast_door.is_closed
	var active_suction: bool = breach_active and not door_sealed

	if _scarf_arrow_root != null:
		_scarf_arrow_root.visible = active_suction
		if active_suction and player != null:
			var bob: float = sin(_time * 12.0) * 0.08
			var slide: float = sin(_time * 8.0) * 0.14
			_scarf_arrow_root.global_position = player.global_position + Vector3(0.35 + slide, 1.25 + bob, 0.35)

	for r in _breach_stream_ribbons:
		var node := r["node"] as MeshInstance3D
		if node == null:
			continue
		node.visible = active_suction
		if active_suction:
			var t: float = fmod(float(r["phase"]) + _time * float(r["speed"]), 1.0)
			node.position.x = lerpf(-23.0, 28.5, t)
			var mat := r["mat"] as StandardMaterial3D
			if mat != null:
				mat.albedo_color.a = sin(t * PI) * 0.68


func _build_hp_pips() -> void:
	for child in hp_row.get_children():
		if child is ColorRect:
			child.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 13)
		pip.color = Color(0.92, 0.34, 0.28)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _get_current_zone() -> AirZone:
	if bay1_zone != null and bay1_zone.get_player_inside() != null:
		return bay1_zone
	if bay2_zone != null and bay2_zone.get_player_inside() != null:
		return bay2_zone
	if bay3_zone != null and bay3_zone.get_player_inside() != null:
		return bay3_zone
	if player != null:
		if player.global_position.x < -6.0:
			return bay1_zone
		elif player.global_position.x < 12.0:
			return bay2_zone
	return bay3_zone


func _refresh_hud() -> void:
	if player == null:
		return
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.92, 0.35, 0.26) if i < player.hp else Color(0.22, 0.25, 0.32, 0.7)

	energy_bar.max_value = maxf(1.0, player.max_normal_energy)
	energy_bar.value = player.normal_energy
	energy_label.text = "%d" % int(roundf(player.normal_energy))
	if player.in_power_zone:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_power)
	elif player.energy_exhausted:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_exhausted)
		energy_label.text = "%d·锁" % int(roundf(player.normal_energy))
	elif player.normal_energy <= 0.05 and player.overcharge_energy > 0.05:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_power)
		energy_label.text = "爆槽"
	else:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_normal)

	for child in overcharge_row.get_children():
		child.queue_free()
	var filled_float: float = player.overcharge_energy / 100.0
	for i in range(player.overcharge_max):
		var slot := ColorRect.new()
		slot.custom_minimum_size = Vector2(16, 16)
		slot.pivot_offset = Vector2(8, 8)
		slot.rotation = deg_to_rad(45.0)
		var fill_amt: float = clampf(filled_float - float(i), 0.0, 1.0)
		if fill_amt >= 0.99:
			slot.color = Color(1.0, 0.84, 0.22, 1.0)
		elif fill_amt > 0.02:
			slot.color = Color(1.0, 0.78, 0.22, 0.35 + fill_amt * 0.55)
		else:
			slot.color = Color(0.26, 0.30, 0.38, 0.75)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(22, 22)
		slot.position = Vector2(3, 3)
		holder.add_child(slot)
		overcharge_row.add_child(holder)

	overcharge_text.text = "%.1f / %d" % [filled_float, player.overcharge_max]
	star_label.text = "金星 %d / %d" % [_collected_stars.size(), _total_stars]

	# 大气状态徽章
	var zone := _get_current_zone()
	var door_closed: bool = blast_door != null and blast_door.is_closed
	if zone != null:
		var state_str: String = zone.get_state_text()
		if breach_active and door_closed and zone != bay3_zone:
			state_str = "已关门复压（Bay 1/2 正常有空气）"
		elif zone == bay3_zone and not breach_active:
			state_str = "外侧深空真空（有 D-26 边界墙）"
		atmo_label.text = "当前区域：%s · %s" % [zone.zone_title, state_str]
		match zone.get_atmosphere_state():
			AirZone.AtmosphereState.PRESSURIZED:
				atmo_label.add_theme_color_override("font_color", Color(0.45, 0.94, 0.96))
			AirZone.AtmosphereState.BREACH_LEAK:
				atmo_label.add_theme_color_override("font_color", Color(1.0, 0.44, 0.32))
			_:
				atmo_label.add_theme_color_override("font_color", Color(0.70, 0.80, 0.98))

	# Bay 2 通风口压力条
	if air_vent != null:
		var pct: int = int(roundf(air_vent.pressure * 100.0))
		vent_bar.value = float(pct)
		if air_vent.is_plugged:
			vent_label.text = "通风口：铁球堵口憋压 %d%%（松开 LB 冲天！）" % pct
			vent_label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.22))
		elif air_vent.is_depressurized:
			vent_label.text = "通风口：失压喷气中（LB / L 铁球可堵）"
			vent_label.add_theme_color_override("font_color", Color(0.56, 0.92, 0.96))
		else:
			vent_label.text = "通风口：已密封静止"
			vent_label.add_theme_color_override("font_color", Color(0.66, 0.78, 0.86))

	# 防爆门与破口状态
	if blast_door != null:
		if blast_door.is_closed:
			door_label.text = "防爆门：已关闭密封（可从左右两侧按 E 重开）"
			door_label.add_theme_color_override("font_color", Color(0.42, 0.94, 0.66))
		elif breach_active:
			door_label.text = "防爆门：开启中（⚠ 破口正在向右侧抽吸！）"
			door_label.add_theme_color_override("font_color", Color(1.0, 0.46, 0.30))
		else:
			door_label.text = "防爆门：开启中（右侧可进入外太空区）"
			door_label.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))

	state_label.text = "主角状态：" + player.get_state_label_text()

	# 上下文 [E] 互动提示
	if blast_door != null and blast_door.is_player_near_either_side(player):
		var side_cn: String = "左侧开关" if blast_door.get_nearest_side(player) == "left" else "右侧开关"
		var act_cn: String = "开启" if blast_door.is_closed else "关闭"
		prompt_label.text = "按 [E] %s双面防爆门（%s）" % [act_cn, side_cn]
		prompt_label.visible = true
	elif _is_near_airlock_switch():
		prompt_label.text = "按 [E] 切换 Bay 1 增压有空气 ↔ 真空"
		prompt_label.visible = true
	elif _is_near_vent_switch():
		prompt_label.text = "按 [E] 切换 Bay 2 通风口失压喷气"
		prompt_label.visible = true
	else:
		prompt_label.visible = false


func _show_toast(message: String, color: Color) -> void:
	if toast_label == null:
		return
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 3.0


func _on_star_collected(star_id: String) -> void:
	_collected_stars[star_id] = true
	if audio_chime != null:
		audio_chime.play_star_pickup()
	_show_toast("拿到金星！(%d / %d · 死后永久保留)" % [_collected_stars.size(), _total_stars], Color(1.0, 0.90, 0.32))
	_refresh_hud()


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_respawn_flash() -> void:
	var tw := create_tween()
	flash_overlay.color = Color(0.98, 0.94, 0.84, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.82, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _apply_cjk_system_font() -> void:
	var sys_font := SystemFont.new()
	sys_font.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])
	var hud_node := get_node_or_null("HUD")
	if hud_node != null:
		_apply_font_recursive(hud_node, sys_font)
	var signs_node := get_node_or_null("WorldSigns")
	if signs_node != null:
		for child in signs_node.get_children():
			if child is Label3D:
				(child as Label3D).font = sys_font


func _apply_font_recursive(node: Node, font: Font) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
