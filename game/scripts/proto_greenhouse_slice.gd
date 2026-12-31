extends Node3D

## 「翡翠温室（Emerald Greenhouse）」2 分钟 G+E 混搭垂直切片总控脚本
## 串联 6 大生态区：
## 1. 阳光入口与存档钟 -> 2. 钟声静默桥 (RT/LB) -> 3. D-40 安全防跌战斗与脆墙藏星
## -> 4. 橙色弹球井道 -> 5. 导磁树冠天轨 (Y/K) 取温室钥 -> 6. 熔金圣殿门与通关圣殿

@onready var player: EevoPlayer = $EevoPlayer
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var slice_key: SliceKey = $Interactables/SliceKey
@onready var slice_gate: SliceGate = $Interactables/SliceGate
@onready var victory_trigger: Area3D = $Interactables/VictoryTrigger

@onready var turbine_wheel: Node3D = $BackgroundArchitecture/CentralMachineryCore/TurbineWheel
@onready var outer_gold_ring: Node3D = $BackgroundArchitecture/OuterGoldRing
@onready var inner_gold_ring: Node3D = $BackgroundArchitecture/InnerGoldRing

@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_panel: PanelContainer = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBorder
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBorder/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var power_badge: Label = $HUD/TopLeft/Panel/VBox/PowerBadge
@onready var overcharge_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/OverchargeRow/Slots
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeRow/OverchargeText
@onready var key_label: Label = $HUD/TopLeft/Panel/VBox/MetaRow/KeyLabel
@onready var star_label: Label = $HUD/TopLeft/Panel/VBox/MetaRow/StarLabel
@onready var timer_label: Label = $HUD/TopLeft/Panel/VBox/MetaRow/TimerLabel
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var hint_line1: Label = $HUD/BottomLeft/HintPanel/VBox/Line1
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay
@onready var victory_overlay: Control = $HUD/VictoryOverlay
@onready var victory_stats_label: Label = $HUD/VictoryOverlay/CenterBox/Panel/VBox/StatsLabel
@onready var victory_replay_btn: Button = $HUD/VictoryOverlay/CenterBox/Panel/VBox/ReplayButton

var has_key: bool = false
var slice_completed: bool = false
var elapsed_time: float = 0.0
var collected_stars: Dictionary = {}
var total_stars: int = 0

var _start_spawn: Vector3 = Vector3(-21.5, 0.9, 0.0)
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
	_apply_cjk_system_font()
	_start_spawn = player.global_position
	player.audio_chime = audio_chime

	# 连接主角核心信号
	player.stats_changed.connect(_refresh_hud)
	player.state_feedback.connect(_show_toast)
	player.chime_started.connect(_on_chime_started)
	player.chime_stopped.connect(_on_chime_stopped)
	player.camera_shake_requested.connect(_on_camera_shake)
	player.hitstop_requested.connect(_on_hitstop)
	player.respawn_flash_requested.connect(_on_respawn_flash)

	# 准备能量条边框样式（常规翡翠蓝 / 通电金边 / 力竭警告红边）
	_energy_border_normal = StyleBoxFlat.new()
	_energy_border_normal.bg_color = Color(0.05, 0.12, 0.12, 0.90)
	_energy_border_normal.border_width_left = 2
	_energy_border_normal.border_width_top = 2
	_energy_border_normal.border_width_right = 2
	_energy_border_normal.border_width_bottom = 2
	_energy_border_normal.border_color = Color(0.26, 0.72, 0.62, 0.85)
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

	# 连接场景互动组件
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
	total_stars = stars.size()
	for s in stars:
		var star := s as StarPickup
		if star != null:
			star.collected.connect(_on_star_collected)

	if slice_key != null:
		slice_key.collected.connect(_on_slice_key_collected)
	if slice_gate != null:
		slice_gate.unlocked.connect(_on_slice_gate_unlocked)
		slice_gate.locked_bumped.connect(_on_slice_gate_locked_bumped)
	if victory_trigger != null:
		victory_trigger.body_entered.connect(_on_victory_trigger_entered)
	if victory_replay_btn != null:
		victory_replay_btn.pressed.connect(_reset_slice)
	if victory_overlay != null:
		victory_overlay.visible = false

	_refresh_hud()
	_show_toast("欢迎来到翡翠温室！目标：取得右上方「温室钥」开启终点圣殿", Color(0.56, 0.96, 0.78))


func _process(delta: float) -> void:
	if not slice_completed:
		elapsed_time += delta
		_update_timer_label()

	_update_camera(delta)
	_animate_background_machinery(delta)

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
				_reset_slice()
				get_viewport().set_input_as_handled()
			elif ke.physical_keycode == KEY_TAB:
				player.cycle_overcharge_max()
				get_viewport().set_input_as_handled()
			elif ke.physical_keycode == KEY_V:
				player.toggle_jet_mode()
				get_viewport().set_input_as_handled()


func _animate_background_machinery(delta: float) -> void:
	if turbine_wheel != null:
		turbine_wheel.rotation.z += delta * 0.28
	if outer_gold_ring != null:
		outer_gold_ring.rotation.y += delta * 0.04
	if inner_gold_ring != null:
		inner_gold_ring.rotation.y -= delta * 0.065


func _update_camera(delta: float) -> void:
	var target_x: float = clampf(player.global_position.x + player.facing * 2.4, -18.0, 35.5)
	var target_y: float = clampf(player.global_position.y + 1.9, 2.5, 16.5)
	var desired := Vector3(target_x, target_y, 21.5)
	camera.position = camera.position.lerp(desired, minf(1.0, delta * 5.6))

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
		power_badge.text = "⚡ 温室供电花坛：普通能量锁死 100%（不攒爆槽）"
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
		power_badge.add_theme_color_override("font_color", Color(0.42, 0.94, 0.82, 1.0))
		power_badge.visible = true
	else:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_normal)
		power_badge.visible = false

	# 更新爆槽菱形格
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
			slot.color = Color(0.24, 0.32, 0.30, 0.75)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(24, 24)
		slot.position = Vector2(3, 3)
		holder.add_child(slot)
		overcharge_row.add_child(holder)

	overcharge_text.text = "%.1f / %d" % [filled_float, player.overcharge_max]

	if key_label != null:
		if has_key:
			key_label.text = "温室钥: 已获得 ✓"
			key_label.add_theme_color_override("font_color", Color(0.46, 0.98, 0.68))
		else:
			key_label.text = "温室钥: 未获得"
			key_label.add_theme_color_override("font_color", Color(0.95, 0.76, 0.36))

	star_label.text = "星辰 %d / %d" % [collected_stars.size(), total_stars]
	_update_timer_label()
	state_label.text = "状态：" + player.get_state_label_text()


func _update_timer_label() -> void:
	if timer_label == null:
		return
	var mins: int = int(elapsed_time) / 60
	var secs: float = fmod(elapsed_time, 60.0)
	timer_label.text = "用时 %02d:%04.1f" % [mins, secs]


func _show_toast(message: String, color: Color) -> void:
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 2.8


func _on_chime_started() -> void:
	for node in get_tree().get_nodes_in_group(&"chime_platforms"):
		var plat := node as ChimePlatform
		if plat != null:
			plat.set_chime_active(true)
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
	_show_toast("存档钟已敲响！回满血量并更新重生点", Color(1.0, 0.86, 0.36))


func _on_enemy_defeated(_enemy: TestEnemy) -> void:
	if audio_chime != null:
		audio_chime.play_star_pickup()
	_show_toast("守卫铜偶已击破！前去撞碎前方玻璃脆墙吧", Color(1.0, 0.84, 0.34))


func _on_star_collected(star_id: String) -> void:
	collected_stars[star_id] = true
	if audio_chime != null:
		audio_chime.play_star_pickup()
	_show_toast("发现隐藏金星！(%d / %d · 死后永久保留)" % [collected_stars.size(), total_stars], Color(1.0, 0.90, 0.32))
	_refresh_hud()


func _on_slice_key_collected(_key_node: SliceKey) -> void:
	has_key = true
	if audio_chime != null:
		audio_chime.play_star_pickup()
	if slice_gate != null:
		slice_gate.set_key_available(true)
	_refresh_hud()
	_show_toast("取得「翡翠温室钥」！下方圣殿大门已解锁！", Color(0.44, 0.98, 0.72))


func _on_slice_gate_unlocked(_gate: SliceGate) -> void:
	if audio_chime != null:
		audio_chime.play_parry_ding()


func _on_slice_gate_locked_bumped(_gate: SliceGate) -> void:
	_show_toast("圣殿大门已锁：请先乘橙墙弹起，沿顶部磁轨拿到「温室钥」", Color(1.0, 0.76, 0.32))


func _on_victory_trigger_entered(body: Node3D) -> void:
	if slice_completed or not body.is_in_group(&"player"):
		return
	if slice_gate != null and not slice_gate.is_open and not has_key:
		return
	complete_slice()


## 完成切片并弹出结算面板（也可供冒烟测试验证）
func complete_slice() -> void:
	if slice_completed:
		return
	slice_completed = true
	if audio_chime != null:
		audio_chime.play_star_pickup()
	if victory_stats_label != null:
		victory_stats_label.text = "通关用时：%.1f 秒\n收集金星：%d / %d\n温室钥：已获得 ✓" % [
			elapsed_time,
			collected_stars.size(),
			total_stars,
		]
	if victory_overlay != null:
		victory_overlay.visible = true
	_show_toast("翡翠温室通关完成！按 R 可随时重玩", Color(1.0, 0.92, 0.42))


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active:
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstop_active = false


func _on_respawn_flash() -> void:
	var tw := create_tween()
	flash_overlay.color = Color(0.94, 0.98, 0.86, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.78, 0.14)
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


func _reset_slice() -> void:
	has_key = false
	slice_completed = false
	elapsed_time = 0.0
	collected_stars.clear()
	if victory_overlay != null:
		victory_overlay.visible = false

	_restore_enemies_and_brittle_walls()
	for node in get_tree().get_nodes_in_group(&"chime_platforms"):
		var plat := node as ChimePlatform
		if plat != null:
			plat.reset_platform()
	for node in get_tree().get_nodes_in_group(&"energy_orbs"):
		var orb := node as EnergyOrb
		if orb != null:
			orb.reset_orb()
	for node in get_tree().get_nodes_in_group(&"star_pickups"):
		var star := node as StarPickup
		if star != null:
			star.is_collected = false
			var col := star.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if col != null:
				col.disabled = false
			var vis := star.get_node_or_null("VisualRoot") as Node3D
			if vis != null:
				vis.visible = true
				vis.scale = Vector3.ONE
				vis.position = Vector3.ZERO
	if slice_key != null:
		slice_key.reset_key()
	if slice_gate != null:
		slice_gate.reset_gate()

	var bells := get_tree().get_nodes_in_group(&"save_bells")
	for i in range(bells.size()):
		var bell := bells[i] as SaveBell
		if bell != null:
			bell.set_is_current(i == 0)

	player.reset_for_playground(_start_spawn)
	_refresh_hud()
	_show_toast("已按 R 重置翡翠温室切片，祝探索愉快！", Color(0.56, 0.94, 0.80))


## 为 HUD 与 3D 指示牌绑定中文字体，避免缺失字形显示方框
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
	elif node is Button:
		(node as Button).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
