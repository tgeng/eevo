extends Node3D

## 「基础动作与三态撞墙游乐场」总控脚本
## 负责连接主角、存档钟、钟声平台、练习偶、三态墙、HUD 血条/蓝条/爆槽、相机跟随、短顿帧与重置。

@onready var player: EevoPlayer = $EevoPlayer
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime

@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_panel: PanelContainer = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBorder
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBorder/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var power_badge: Label = $HUD/TopLeft/Panel/VBox/PowerBadge
@onready var overcharge_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/OverchargeRow/Slots
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeRow/OverchargeText
@onready var star_label: Label = $HUD/TopLeft/Panel/VBox/MetaRow/StarLabel
@onready var top_left_vbox: VBoxContainer = $HUD/TopLeft/Panel/VBox
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var hint_line1: Label = $HUD/BottomLeft/HintPanel/VBox/Line1
@onready var hint_line2: Label = $HUD/BottomLeft/HintPanel/VBox/Line2
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

var _jet_mode_label: Label = null
var _ultimate_label: Label = null

var _start_spawn: Vector3 = Vector3(-18.5, 1.0, 0.0)
var _collected_stars: Dictionary = {}
var _total_stars: int = 0
var _toast_timer: float = 0.0
var _quit_confirm_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.15
var _hitstop_active: bool = false
var _hp_pips: Array[ColorRect] = []
var _energy_border_normal: StyleBoxFlat
var _energy_border_power: StyleBoxFlat
var _energy_border_exhausted: StyleBoxFlat


func _ready() -> void:
	_setup_jet_mode_hud()
	_apply_cjk_system_font()
	_start_spawn = player.global_position
	player.audio_chime = audio_chime

	# 连接主角信号
	player.stats_changed.connect(_refresh_hud)
	player.state_feedback.connect(_show_toast)
	player.chime_started.connect(_on_chime_started)
	player.chime_stopped.connect(_on_chime_stopped)
	player.camera_shake_requested.connect(_on_camera_shake)
	player.hitstop_requested.connect(_on_hitstop)
	player.respawn_flash_requested.connect(_on_respawn_flash)

	# 准备能量条边框（普通态 vs 通电区亮金边框！）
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

	# 连接场景里的所有互动组件
	var bells := get_tree().get_nodes_in_group(&"save_bells")
	for b in bells:
		var bell := b as SaveBell
		if bell != null:
			bell.activated.connect(_on_save_bell_activated)
			bell.set_is_current(false)
	if not bells.is_empty():
		var first_bell := bells[0] as SaveBell
		if first_bell != null:
			first_bell.set_is_current(true)

	var enemies := get_tree().get_nodes_in_group(&"enemies")
	for e in enemies:
		var enemy := e as TestEnemy
		if enemy != null:
			enemy.set_player_ref(player)
			enemy.defeated.connect(_on_enemy_defeated)

	var stars := get_tree().get_nodes_in_group(&"star_pickups")
	_total_stars = stars.size()
	for s in stars:
		var star := s as StarPickup
		if star != null:
			star.collected.connect(_on_star_collected)

	_refresh_hud()
	_show_toast("欢迎！X/J 三向鞭击 · Y/K 敲钟 · RT/U 拉环/磁吸 · LT/Q 大招(N切) · LB 弹反(棘刺墙必按！)", Color(0.55, 0.88, 0.90))


func _process(delta: float) -> void:
	_update_camera(delta)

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
			if ke.physical_keycode == KEY_R:
				_reset_playground()
			elif ke.physical_keycode == KEY_TAB:
				player.cycle_overcharge_max()
				get_viewport().set_input_as_handled()
			elif ke.physical_keycode == KEY_V:
				player.toggle_jet_mode()
				get_viewport().set_input_as_handled()
			elif ke.physical_keycode == KEY_N:
				player.cycle_ultimate()
				get_viewport().set_input_as_handled()


func _update_camera(delta: float) -> void:
	var target_x: float = clampf(player.global_position.x + player.facing * 2.2, -16.5, 22.8)
	var target_y: float = clampf(player.global_position.y + 1.8, 1.8, 13.8)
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


func _build_hp_pips() -> void:
	for child in hp_row.get_children():
		if child is ColorRect:
			child.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(24, 14)
		pip.color = Color(0.92, 0.34, 0.28)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_hud() -> void:
	for i in range(_hp_pips.size()):
		if i < player.hp:
			_hp_pips[i].color = Color(0.92, 0.35, 0.26)
		else:
			_hp_pips[i].color = Color(0.22, 0.25, 0.32, 0.7)

	energy_bar.max_value = maxf(1.0, player.max_normal_energy)
	energy_bar.value = player.normal_energy
	if not is_equal_approx(player.max_normal_energy, EevoPlayer.MAX_NORMAL_ENERGY):
		energy_label.text = "%d/%d" % [int(roundf(player.normal_energy)), int(roundf(player.max_normal_energy))]
	else:
		energy_label.text = "%d" % int(roundf(player.normal_energy))
	if player.in_power_zone:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_power)
		power_badge.text = "⚡ 通电：普通能量锁死 100%（不攒爆槽、不免爆槽消耗）"
		power_badge.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28, 1.0))
		power_badge.visible = true
	elif player.energy_exhausted:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_exhausted)
		if player.is_regenerating:
			power_badge.text = "力竭（静止回满 100% 中…）"
		else:
			power_badge.text = "力竭：需完全静止回满 100% 才可再用技能"
		power_badge.add_theme_color_override("font_color", Color(0.95, 0.40, 0.34, 1.0))
		power_badge.visible = true
	elif player.is_regenerating:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_normal)
		power_badge.text = "回能：静止自动恢复中"
		power_badge.add_theme_color_override("font_color", Color(0.42, 0.92, 0.94, 1.0))
		power_badge.visible = true
	else:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_normal)
		power_badge.visible = false

	# 更新金色菱形爆槽格（1 ~ 5 上限）
	for child in overcharge_row.get_children():
		child.queue_free()
	var filled_float: float = player.overcharge_energy / 100.0
	for i in range(player.overcharge_max):
		var slot := ColorRect.new()
		slot.custom_minimum_size = Vector2(18, 18)
		slot.pivot_offset = Vector2(9, 9)
		slot.rotation = deg_to_rad(45.0)
		var fill_amt: float = clampf(filled_float - float(i), 0.0, 1.0)
		if fill_amt >= 0.99:
			slot.color = Color(1.0, 0.84, 0.22, 1.0)
		elif fill_amt > 0.02:
			slot.color = Color(1.0, 0.78, 0.22, 0.35 + fill_amt * 0.55)
		else:
			slot.color = Color(0.26, 0.30, 0.38, 0.75)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(24, 24)
		slot.position = Vector2(3, 3)
		holder.add_child(slot)
		overcharge_row.add_child(holder)

	overcharge_text.text = "%.1f / %d" % [filled_float, player.overcharge_max]
	star_label.text = "金星 %d / %d" % [_collected_stars.size(), _total_stars]
	if _jet_mode_label != null:
		if player.jet_mode_unlocked:
			_jet_mode_label.text = "冲刺模式：[后期 · 全向持续喷气]（V 切前期短冲）"
			_jet_mode_label.add_theme_color_override("font_color", Color(0.46, 0.94, 0.96))
		else:
			_jet_mode_label.text = "冲刺模式：[前期 · 短距冲刺]（V 切后期持续喷气）"
			_jet_mode_label.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
	if _ultimate_label != null:
		var ready: bool = player.overcharge_energy >= EevoPlayer.ULTIMATE_COST - 0.001
		_ultimate_label.text = "大招[N切 · LT/Q]：%s%s" % [
			player.get_ultimate_name(),
			"（可释放！）" if ready else "（需 1 格爆槽）",
		]
		_ultimate_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28) if ready else Color(0.76, 0.72, 0.62))
	state_label.text = "状态：" + player.get_state_label_text()


## 初始化 D-33 喷气模式 / D-62 大招标签与底部热键提示（不改动场景文件，直接动态注入）
func _setup_jet_mode_hud() -> void:
	if top_left_vbox != null and _jet_mode_label == null:
		_jet_mode_label = Label.new()
		_jet_mode_label.name = "JetModeLabel"
		_jet_mode_label.add_theme_font_size_override("font_size", 14)
		top_left_vbox.add_child(_jet_mode_label)
		var state_idx: int = state_label.get_index() if state_label != null else top_left_vbox.get_child_count() - 1
		top_left_vbox.move_child(_jet_mode_label, state_idx)
	if top_left_vbox != null and _ultimate_label == null:
		_ultimate_label = Label.new()
		_ultimate_label.name = "UltimateLabel"
		_ultimate_label.add_theme_font_size_override("font_size", 14)
		top_left_vbox.add_child(_ultimate_label)
		var state_idx2: int = state_label.get_index() if state_label != null else top_left_vbox.get_child_count() - 1
		top_left_vbox.move_child(_ultimate_label, state_idx2)
	if hint_line1 != null:
		hint_line1.text = "A/Space 跳/开伞/水母 ｜ B/F 黑铁球 ｜ X/J 三向鞭击(下劈弹跳) ｜ Y/K 敲钟(免费) ｜ RT/U 拉环/磁吸 ｜ LT/Q 大招 ｜ LB/L 缩钟/弹反吞弹/哑钟 ｜ RB/Shift 冲刺/喷气"
	if hint_line2 != null:
		hint_line2.text = "测试热键：N 切大招(4选1) ｜ V 切短冲/持续喷气 ｜ Tab 切爆槽上限(1~5) ｜ R 重置位置、脆墙、小怪与移动台 ｜ Esc 连按两次退出"


func _show_toast(message: String, color: Color) -> void:
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 2.6


func _on_chime_started() -> void:
	for node in get_tree().get_nodes_in_group(&"chime_platforms"):
		var plat := node as ChimePlatform
		if plat != null:
			plat.set_chime_active(true)
	# 在存档钟附近敲 Y/K 也能直接触发存档刷新！
	for node in get_tree().get_nodes_in_group(&"save_bells"):
		var bell := node as SaveBell
		if bell != null and bell.global_position.distance_to(player.global_position) <= 4.0:
			bell.trigger_save()


func _on_chime_stopped() -> void:
	for node in get_tree().get_nodes_in_group(&"chime_platforms"):
		var plat := node as ChimePlatform
		if plat != null:
			plat.set_chime_active(false)


func _on_save_bell_activated(bell_node: SaveBell, spawn_pos: Vector3) -> void:
	for b in get_tree().get_nodes_in_group(&"save_bells"):
		var other := b as SaveBell
		if other != null:
			other.set_is_current(other == bell_node)
	player.on_saved_at(spawn_pos)
	_restore_enemies_and_brittle_walls()
	_show_toast("存档钟已敲响！回满血、重置测试小怪与脆墙", Color(1.0, 0.86, 0.36))


func _on_enemy_defeated(_enemy: TestEnemy) -> void:
	if audio_chime != null:
		audio_chime.play_star_pickup()
	_show_toast("练习偶被击败！（碰存档钟或按 R 可刷新）", Color(1.0, 0.84, 0.34))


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


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or player.has_swallowed_projectile:
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_active = false
	if not player.has_swallowed_projectile:
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	var tw := create_tween()
	flash_overlay.color = Color(0.98, 0.94, 0.84, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.82, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _restore_enemies_and_brittle_walls() -> void:
	for node in get_tree().get_nodes_in_group(&"brittle_walls"):
		var wall := node as WallSurface
		if wall != null:
			wall.reset_surface()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as TestEnemy
		if enemy != null:
			enemy.reset_enemy()
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		node.queue_free()


func _reset_playground() -> void:
	_restore_enemies_and_brittle_walls()
	for node in get_tree().get_nodes_in_group(&"chime_platforms"):
		var plat := node as ChimePlatform
		if plat != null:
			plat.reset_platform()
	for node in get_tree().get_nodes_in_group(&"energy_orbs"):
		var orb := node as EnergyOrb
		if orb != null:
			orb.reset_orb()
	player.reset_for_playground(_start_spawn)
	_show_toast("已按 R 重置位置、脆墙、练习偶与移动台", Color(0.55, 0.90, 0.92))


## 为 HUD 与场景中的 3D 指示牌绑定中文字体，避免默认字体缺字显示方框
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
				var lbl := child as Label3D
				lbl.font = sys_font


func _apply_font_recursive(node: Node, font: Font) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
