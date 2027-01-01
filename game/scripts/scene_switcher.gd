extends Node

## 全局原型快速切换器（Autoload）
## 单一真相源管理 F1~F5 基础沙盒、01~15 编号 Boss 花名册与 ` 快速切换选单。
## 随时按 ` 呼出半透明切换层，或按 F1~F7 / F9~F12 直达场景、F8 返回原型总菜单、Alt+Enter 切换全屏。

const HUB_SCENE: String = "res://scenes/proto_hub.tscn"

const SANDBOX_ROSTER: Array[Dictionary] = [
	{
		"id": "F1",
		"key_label": "F1",
		"hotkey": KEY_F1,
		"name": "动作与三态游乐场",
		"short_name": "游乐场",
		"desc": "A 跳/飘/水母 · B 黑铁球 · X 鞭击/pogo · Y 敲钟 · RT 拉环/磁吸 · LB 0耗弹反/时停 · LT 大招(N切)",
		"path": "res://scenes/playground.tscn",
		"accent": Color(0.95, 0.78, 0.34),
	},
	{
		"id": "F2",
		"key_label": "F2",
		"hotkey": KEY_F2,
		"name": "径向重力 · 自动转正",
		"short_name": "径向重力",
		"desc": "1.0g→0.0g · 有重力镜头转正 · 0g 悬停回蓝 · T 断船偏移 · C 转正速度 · G 传送点",
		"path": "res://scenes/proto_radial_gravity.tscn",
		"accent": Color(0.46, 0.90, 0.94),
	},
	{
		"id": "F3",
		"key_label": "F3",
		"hotkey": KEY_F3,
		"name": "增压 / 真空风扇 · 防爆门",
		"short_name": "真空风扇",
		"desc": "双态大风扇(1/E) · 真空零升力 · 通风管 B 堵口弹射(2) · 破口漏气防爆门(3/E)",
		"path": "res://scenes/proto_vacuum_fan.tscn",
		"accent": Color(0.96, 0.56, 0.24),
	},
	{
		"id": "F4",
		"key_label": "F4",
		"hotkey": KEY_F4,
		"name": "翡翠温室 2 分钟切片",
		"short_name": "翡翠温室",
		"desc": "敲钟哑钟桥 · D-40 挡边战斗区 · 脆/橙墙弹球 · RT 拉环磁吸 · 拿钥匙开门通关",
		"path": "res://scenes/proto_greenhouse_slice.tscn",
		"accent": Color(0.44, 0.88, 0.62),
	},
	{
		"id": "F5",
		"key_label": "F5",
		"hotkey": KEY_F5,
		"name": "弹珠试航碗（原版甲虫）",
		"short_name": "试航碗",
		"desc": "底/斜橙墙破铜箍瓷盖 · LB 弹反震开铁闸翻肚皮 · D-60 反吐秒碎 · 谢幕摊铲成坡",
		"path": "res://scenes/proto_boss_beetle.tscn",
		"accent": Color(0.92, 0.50, 0.24),
	},
]

const BOSS_ROSTER: Array[Dictionary] = [
	{
		"id": "01",
		"name": "弹珠机 Boss",
		"tag": "F6",
		"hotkey": KEY_F6,
		"desc": "按B+初速才弹 · B+LB 唯一打Boss弹射(18HP封顶) · 3条发光长轨时停人肉重炮 · 100HP 8招",
		"path": "res://scenes/proto_boss_pinball_whitebox.tscn",
		"accent": Color(0.35, 0.95, 1.0),
	},
	{
		"id": "02",
		"name": "爪子 Boss",
		"tag": "F12",
		"hotkey": KEY_F12,
		"desc": "单只中立摇铃巨爪 · 撞击激光锁(D-83/84) · LB 滑脱 / B+LB 荡偏反抓 18/22 HP",
		"path": "res://scenes/proto_boss_claw.tscn",
		"accent": Color(0.42, 0.80, 0.98),
	},
	{
		"id": "03",
		"name": "翻房电箱 Boss",
		"tag": "F9",
		"hotkey": KEY_F9,
		"desc": "横竖斜 4 连 12 HP · 整厅 90°/180° 顺滑转屏重落多米诺连消 · G 手动翻盘",
		"path": "res://scenes/proto_boss_connect4.tscn",
		"accent": Color(0.96, 0.68, 0.26),
	},
	{
		"id": "04",
		"name": "声呐铁鹭 Boss",
		"tag": "F10",
		"hotkey": KEY_F10,
		"desc": "10×6 砸 0 BFS 连掀 · Y 红旗+真空声呐 · LB 哑钟拆雷时停反吐 · B+LB 踹王入雷阵",
		"path": "res://scenes/proto_boss_minesweeper.tscn",
		"accent": Color(0.95, 0.42, 0.38),
	},
	{
		"id": "05",
		"name": "砸锤监工 Boss",
		"tag": "F11",
		"hotkey": KEY_F11,
		"desc": "X/J 拍立缺口 · Y 敲钟切道闸 · B+LB 撞首牌百连倒 · 末段 4t 锚牌 18 HP 砸扁",
		"path": "res://scenes/proto_boss_domino.tscn",
		"accent": Color(0.88, 0.74, 0.32),
	},
	{
		"id": "06",
		"name": "镜子飞蛾 Boss",
		"tag": "F7",
		"hotkey": KEY_F7,
		"desc": "与 F6 一疯一静 · D-60 真时停 2 次反库虚线 · 彩玉 8/12 HP · 清完黑 8 核爆 20 HP",
		"path": "res://scenes/proto_boss_billiards.tscn",
		"accent": Color(0.28, 0.86, 0.72),
	},
	{
		"id": "07",
		"name": "双轨炮台 Boss",
		"tag": "C-03",
		"hotkey": 0,
		"desc": "预留原型位 C-03 · 双轨炮台 Boss（尚未实装）",
		"path": "res://scenes/proto_boss_turret.tscn",
		"accent": Color(0.94, 0.54, 0.38),
	},
	{
		"id": "08",
		"name": "双环飞车 Boss",
		"tag": "A3",
		"hotkey": 0,
		"desc": "预留原型位 A3 · 双环飞车 Boss（尚未实装）",
		"path": "res://scenes/proto_boss_ringcar.tscn",
		"accent": Color(0.56, 0.78, 0.96),
	},
	{
		"id": "09",
		"name": "圈地大茧 Boss",
		"tag": "C-04",
		"hotkey": 0,
		"desc": "预留原型位 C-04 · 圈地大茧 Boss（尚未实装）",
		"path": "res://scenes/proto_boss_cocoon.tscn",
		"accent": Color(0.52, 0.86, 0.66),
	},
	{
		"id": "10",
		"name": "电线虫 Boss",
		"tag": "A6",
		"hotkey": 0,
		"desc": "预留原型位 A6 · 电线虫 Boss（尚未实装）",
		"path": "res://scenes/proto_boss_cableworm.tscn",
		"accent": Color(0.92, 0.82, 0.36),
	},
	{
		"id": "11",
		"name": "三色夹炉 Boss",
		"tag": "C-01",
		"hotkey": 0,
		"desc": "预留原型位 C-01 · 三色夹炉 Boss（尚未实装）",
		"path": "res://scenes/proto_boss_furnace.tscn",
		"accent": Color(0.96, 0.48, 0.34),
	},
	{
		"id": "12",
		"name": "跳电高塔 Boss",
		"tag": "C-02",
		"hotkey": 0,
		"desc": "预留原型位 C-02 · 跳电高塔 Boss（尚未实装）",
		"path": "res://scenes/proto_boss_relay.tscn",
		"accent": Color(0.42, 0.88, 0.94),
	},
	{
		"id": "13",
		"name": "拼房坦克 Boss",
		"tag": "W-5",
		"hotkey": 0,
		"desc": "预留原型位 W-5 · 拼房坦克 Boss（尚未实装）",
		"path": "res://scenes/proto_boss_slidingbay.tscn",
		"accent": Color(0.84, 0.68, 0.44),
	},
	{
		"id": "14",
		"name": "音游大钟 Boss",
		"tag": "#7",
		"hotkey": 0,
		"desc": "预留原型位 #7 · 音游大钟 Boss（尚未实装）",
		"path": "res://scenes/proto_boss_organ.tscn",
		"accent": Color(0.76, 0.64, 0.96),
	},
	{
		"id": "15",
		"name": "拼船巨像 Boss",
		"tag": "#9",
		"hotkey": 0,
		"desc": "预留原型位 #9 · 拼船巨像 Boss（尚未实装）",
		"path": "res://scenes/proto_boss_colossus.tscn",
		"accent": Color(0.96, 0.78, 0.32),
	},
]

const COLOR_BG_PANEL := Color(0.045, 0.075, 0.135, 0.95)
const COLOR_BG_BACKDROP := Color(0.015, 0.028, 0.055, 0.72)
const COLOR_GOLD := Color(0.96, 0.80, 0.34, 1.0)
const COLOR_GOLD_BORDER := Color(0.86, 0.68, 0.30, 0.78)
const COLOR_TEXT_MAIN := Color(0.95, 0.95, 0.92, 1.0)
const COLOR_TEXT_MUTED := Color(0.66, 0.75, 0.84, 1.0)
const COLOR_WARN := Color(0.96, 0.62, 0.32, 1.0)
const COLOR_ERROR := Color(0.96, 0.44, 0.42, 1.0)

var SCENE_MAP: Dictionary = {}

var _overlay_layer: CanvasLayer = null
var _jump_label: Label = null
var _boss_buttons: Dictionary = {}
var _sandbox_buttons: Dictionary = {}
var _hub_button: Button = null
var _overlay_open: bool = false
var _prev_paused: bool = false
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _jump_buffer: String = ""
var _cjk_font: SystemFont = null


func _ready() -> void:
	# 保持暂停期间仍可响应 ` / Esc / F1~F12，避免选单把自己锁死。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rebuild_scene_map()
	if DisplayServer.get_name() == "headless":
		return
	apply_half_screen_window()


func _rebuild_scene_map() -> void:
	SCENE_MAP.clear()
	for entry in SANDBOX_ROSTER:
		var hk: int = int(entry.get("hotkey", 0))
		if hk != 0:
			SCENE_MAP[hk] = str(entry["path"])
	for entry in BOSS_ROSTER:
		var hk: int = int(entry.get("hotkey", 0))
		if hk != 0:
			SCENE_MAP[hk] = str(entry["path"])
	SCENE_MAP[KEY_F8] = HUB_SCENE


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return

	if ke.physical_keycode == KEY_ENTER and ke.alt_pressed:
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return

	var has_sys_mod := ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed
	if not has_sys_mod and (ke.physical_keycode == KEY_QUOTELEFT or ke.keycode == KEY_QUOTELEFT):
		toggle_overlay()
		get_viewport().set_input_as_handled()
		return

	if SCENE_MAP.has(ke.physical_keycode):
		var target_path: String = str(SCENE_MAP[ke.physical_keycode])
		switch_to(target_path)
		get_viewport().set_input_as_handled()
		return

	if not _overlay_open:
		return

	_handle_overlay_key(ke)


func _handle_overlay_key(ke: InputEventKey) -> void:
	var vp := get_viewport()
	if ke.physical_keycode == KEY_ESCAPE or ke.keycode == KEY_ESCAPE:
		_close_overlay(true)
		vp.set_input_as_handled()
		return

	if ke.physical_keycode == KEY_BACKSPACE or ke.keycode == KEY_BACKSPACE:
		if _jump_buffer.length() > 0:
			_jump_buffer = _jump_buffer.substr(0, _jump_buffer.length() - 1)
			_update_jump_indicator()
			_refresh_overlay_states()
		vp.set_input_as_handled()
		return

	if ke.physical_keycode == KEY_ENTER or ke.physical_keycode == KEY_KP_ENTER:
		if _jump_buffer.length() > 0:
			var normalized := _jump_buffer.pad_zeros(2)
			_try_jump_by_id(normalized)
			vp.set_input_as_handled()
		return

	var digit := _extract_digit(ke)
	if digit != "" and not (ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed):
		if _jump_buffer.length() >= 2:
			_jump_buffer = digit
		else:
			_jump_buffer += digit
		_update_jump_indicator()
		_refresh_overlay_states()
		if _jump_buffer.length() == 2:
			_try_jump_by_id(_jump_buffer)
		vp.set_input_as_handled()
		return

	# 放行方向键与 Tab 供按钮焦点导航，其余按键吞掉防止透传给后台场景。
	var allow_nav := ke.physical_keycode in [KEY_TAB, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]
	if not allow_nav:
		vp.set_input_as_handled()


func _extract_digit(ke: InputEventKey) -> String:
	var code := ke.physical_keycode
	if code >= KEY_0 and code <= KEY_9:
		return str(code - KEY_0)
	if code >= KEY_KP_0 and code <= KEY_KP_9:
		return str(code - KEY_KP_0)
	var kcode := ke.keycode
	if kcode >= KEY_0 and kcode <= KEY_9:
		return str(kcode - KEY_0)
	if kcode >= KEY_KP_0 and kcode <= KEY_KP_9:
		return str(kcode - KEY_KP_0)
	return ""


func _try_jump_by_id(id: String) -> void:
	var entry := get_boss_by_id(id)
	if entry.is_empty():
		_set_jump_status("编号：%s · 无效（01~15）" % id, COLOR_ERROR)
		return
	var target_path := str(entry["path"])
	if not is_scene_built(target_path):
		_set_jump_status("编号：%s · %s（待实装）" % [id, str(entry["name"])], COLOR_WARN)
		return
	switch_to(target_path)


## 按 ID 查询 BOSS_ROSTER 单条记录（未命中返回空字典）。
func get_boss_by_id(id: String) -> Dictionary:
	for entry in BOSS_ROSTER:
		if str(entry["id"]) == id:
			return entry
	return {}


## 检查场景资源是否已落盘可加载。
func is_scene_built(scene_path: String) -> bool:
	return scene_path != "" and ResourceLoader.exists(scene_path)


## 复用统一中文字体实例，避免每个场景重复构造 SystemFont。
func create_cjk_font() -> SystemFont:
	if _cjk_font == null:
		_cjk_font = SystemFont.new()
		_cjk_font.font_names = PackedStringArray([
			"PingFang SC",
			"Hiragino Sans GB",
			"Heiti SC",
			"STHeiti",
			"Noto Sans CJK SC",
			"Arial Unicode MS",
		])
	return _cjk_font


## 构造统一的深海墨蓝玻璃态卡片样式。
func make_card_style(
	bg: Color,
	border: Color,
	border_left: int = 4,
	border_other: int = 1,
	radius: int = 8,
	margin_h: int = 14,
	margin_v: int = 8
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_width_left = border_left
	style.border_width_top = border_other
	style.border_width_right = border_other
	style.border_width_bottom = border_other
	style.border_color = border
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_right = radius
	style.corner_radius_bottom_left = radius
	style.content_margin_left = margin_h
	style.content_margin_right = margin_h
	style.content_margin_top = margin_v
	style.content_margin_bottom = margin_v
	return style


## 切换 ` 快速切换选单的显隐状态。
func toggle_overlay() -> void:
	if _overlay_open:
		_close_overlay(true)
	else:
		_open_overlay()


func _open_overlay() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not _ensure_overlay():
		return
	var tree := get_tree()
	if tree == null:
		return
	if not _overlay_open:
		# 暂停 SceneTree 而非改写 time_scale，保留原有顿帧/慢动作状态不被污染。
		_prev_paused = tree.paused
		_prev_mouse_mode = Input.mouse_mode
		tree.paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_overlay_open = true
	_jump_buffer = ""
	_update_jump_indicator()
	_refresh_overlay_states()
	_overlay_layer.visible = true


func _close_overlay(restore_state: bool) -> void:
	_overlay_open = false
	_jump_buffer = ""
	if _overlay_layer != null:
		_overlay_layer.visible = false
	var tree := get_tree()
	if tree != null and restore_state:
		tree.paused = _prev_paused
		Input.mouse_mode = _prev_mouse_mode


func _ensure_overlay() -> bool:
	if _overlay_layer != null:
		return true
	var font := create_cjk_font()

	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "QuickSwitchOverlay"
	_overlay_layer.layer = 120
	_overlay_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay_layer.visible = false
	add_child(_overlay_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = COLOR_BG_BACKDROP
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_close_overlay(true)
	)
	root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := make_card_style(COLOR_BG_PANEL, COLOR_GOLD_BORDER, 2, 2, 14, 28, 24)
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.56)
	panel_style.shadow_size = 24
	panel_style.shadow_offset = Vector2(0, 8)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	# 顶部栏：标题 + 编号直达指示器
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 16)
	vbox.add_child(top_bar)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	top_bar.add_child(title_box)

	var title := Label.new()
	title.text = "快速切换 · 按 ` / Esc 关闭"
	title.add_theme_font_override("font", font)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", COLOR_GOLD)
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "输入编号 01~15 + Enter（或输满 2 位自动直达）· 直接点击卡片切换"
	subtitle.add_theme_font_override("font", font)
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	title_box.add_child(subtitle)

	var jump_pill := PanelContainer.new()
	jump_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	jump_pill.add_theme_stylebox_override(
		"panel",
		make_card_style(Color(0.08, 0.13, 0.22, 0.96), Color(0.86, 0.68, 0.30, 0.55), 1, 1, 8, 16, 8)
	)
	top_bar.add_child(jump_pill)

	_jump_label = Label.new()
	_jump_label.custom_minimum_size = Vector2(210, 0)
	_jump_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_jump_label.add_theme_font_override("font", font)
	_jump_label.add_theme_font_size_override("font_size", 16)
	_jump_label.add_theme_color_override("font_color", COLOR_GOLD)
	jump_pill.add_child(_jump_label)

	# 3 列 Boss 网格（01~15）
	var boss_grid := GridContainer.new()
	boss_grid.columns = 3
	boss_grid.add_theme_constant_override("h_separation", 12)
	boss_grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(boss_grid)

	_boss_buttons.clear()
	for entry in BOSS_ROSTER:
		var id := str(entry["id"])
		var btn := _create_boss_overlay_button(entry, font)
		boss_grid.add_child(btn)
		_boss_buttons[id] = btn

	var sep := HSeparator.new()
	var sep_style := StyleBoxLine.new()
	sep_style.color = Color(0.84, 0.66, 0.28, 0.28)
	sep_style.thickness = 1
	sep.add_theme_stylebox_override("separator", sep_style)
	vbox.add_child(sep)

	# 底部紧凑条：F1~F5 基础沙盒 + F8 总菜单
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 10)
	vbox.add_child(bottom_row)

	_sandbox_buttons.clear()
	for entry in SANDBOX_ROSTER:
		var sid := str(entry["id"])
		var btn := _create_compact_button(
			"%s · %s" % [str(entry["key_label"]), str(entry["short_name"])],
			entry["accent"] as Color,
			str(entry["path"]),
			font
		)
		bottom_row.add_child(btn)
		_sandbox_buttons[sid] = btn

	_hub_button = _create_compact_button("F8 · 总菜单", COLOR_GOLD, HUB_SCENE, font)
	bottom_row.add_child(_hub_button)

	_update_jump_indicator()
	_refresh_overlay_states()
	return true


func _create_boss_overlay_button(entry: Dictionary, font: Font) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(360, 62)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_ALL

	var inner := VBoxContainer.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 14.0
	inner.offset_top = 8.0
	inner.offset_right = -12.0
	inner.offset_bottom = -8.0
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 2)
	btn.add_child(inner)

	var line_top := HBoxContainer.new()
	line_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line_top.add_theme_constant_override("separation", 8)
	inner.add_child(line_top)

	var title_lbl := Label.new()
	title_lbl.name = "TitleLbl"
	title_lbl.text = "%s · %s" % [str(entry["id"]), str(entry["name"])]
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.add_theme_font_override("font", font)
	title_lbl.add_theme_font_size_override("font_size", 15)
	line_top.add_child(title_lbl)

	var badge_lbl := Label.new()
	badge_lbl.name = "BadgeLbl"
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_lbl.add_theme_font_override("font", font)
	badge_lbl.add_theme_font_size_override("font_size", 12)
	line_top.add_child(badge_lbl)

	var meta_lbl := Label.new()
	meta_lbl.name = "MetaLbl"
	meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_lbl.add_theme_font_override("font", font)
	meta_lbl.add_theme_font_size_override("font_size", 12)
	inner.add_child(meta_lbl)

	var target_path := str(entry["path"])
	btn.pressed.connect(func() -> void:
		switch_to(target_path)
	)
	return btn


func _create_compact_button(label_text: String, accent: Color, target_path: String, font: Font) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, 44)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_override("font", font)
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	btn.add_theme_color_override("font_hover_color", COLOR_GOLD)
	btn.add_theme_stylebox_override("normal", make_card_style(Color(0.08, 0.13, 0.21, 0.92), Color(accent.r, accent.g, accent.b, 0.65), 3, 1, 8, 10, 6))
	var hover := make_card_style(Color(0.14, 0.22, 0.34, 0.98), accent, 4, 2, 8, 10, 6)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.pressed.connect(func() -> void:
		switch_to(target_path)
	)
	return btn


func _refresh_overlay_states() -> void:
	var cur_path := _get_current_scene_path()
	for entry in BOSS_ROSTER:
		var id := str(entry["id"])
		var btn := _boss_buttons.get(id) as Button
		if btn == null:
			continue
		var path := str(entry["path"])
		var built := is_scene_built(path)
		var is_current := built and cur_path == path
		var is_prefix_match := _jump_buffer.length() > 0 and id.begins_with(_jump_buffer)
		var is_exact_match := _jump_buffer.length() == 2 and id == _jump_buffer
		var accent := entry["accent"] as Color

		btn.disabled = not built
		var title_lbl := btn.find_child("TitleLbl", true, false) as Label
		var badge_lbl := btn.find_child("BadgeLbl", true, false) as Label
		var meta_lbl := btn.find_child("MetaLbl", true, false) as Label

		if built:
			var border_col := COLOR_GOLD if (is_current or is_exact_match) else (accent if is_prefix_match else Color(accent.r, accent.g, accent.b, 0.72))
			var bg_col := Color(0.14, 0.20, 0.30, 0.98) if (is_current or is_exact_match) else (Color(0.11, 0.17, 0.27, 0.95) if is_prefix_match else Color(0.08, 0.13, 0.21, 0.92))
			var normal_s := make_card_style(bg_col, border_col, 5 if is_current or is_exact_match else 4, 2 if is_current or is_exact_match else 1, 8, 14, 8)
			var hover_s := make_card_style(Color(0.15, 0.23, 0.34, 0.99), COLOR_GOLD if is_current else accent, 6, 2, 8, 14, 8)
			btn.add_theme_stylebox_override("normal", normal_s)
			btn.add_theme_stylebox_override("hover", hover_s)
			btn.add_theme_stylebox_override("focus", hover_s)
			btn.add_theme_stylebox_override("pressed", hover_s)
			if title_lbl != null:
				title_lbl.add_theme_color_override("font_color", COLOR_GOLD if is_current else COLOR_TEXT_MAIN)
			if badge_lbl != null:
				badge_lbl.text = "当前" if is_current else str(entry["tag"])
				badge_lbl.add_theme_color_override("font_color", COLOR_GOLD if is_current else accent)
			if meta_lbl != null:
				meta_lbl.text = "%s · 可玩" % str(entry["tag"]) if is_current else "已实装 · 点击或按编号直达"
				meta_lbl.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
		else:
			var dim_border := COLOR_WARN if is_exact_match else (Color(accent.r, accent.g, accent.b, 0.35) if is_prefix_match else Color(0.32, 0.40, 0.50, 0.32))
			var dim_bg := Color(0.08, 0.10, 0.15, 0.72) if is_exact_match else Color(0.055, 0.082, 0.132, 0.62)
			var disabled_s := make_card_style(dim_bg, dim_border, 4 if is_exact_match else 3, 1, 8, 14, 8)
			btn.add_theme_stylebox_override("disabled", disabled_s)
			btn.add_theme_stylebox_override("normal", disabled_s)
			if title_lbl != null:
				title_lbl.add_theme_color_override("font_color", Color(0.62, 0.68, 0.75, 0.78))
			if badge_lbl != null:
				badge_lbl.text = "待实装"
				badge_lbl.add_theme_color_override("font_color", COLOR_WARN if is_exact_match else Color(0.62, 0.66, 0.72, 0.75))
			if meta_lbl != null:
				meta_lbl.text = "编号位 %s" % str(entry["tag"])
				meta_lbl.add_theme_color_override("font_color", Color(0.46, 0.54, 0.62, 0.72))

	for entry in SANDBOX_ROSTER:
		var sid := str(entry["id"])
		var sbtn := _sandbox_buttons.get(sid) as Button
		if sbtn == null:
			continue
		var spath := str(entry["path"])
		var is_cur := cur_path == spath
		var saccent := entry["accent"] as Color
		sbtn.disabled = not is_scene_built(spath)
		var border := COLOR_GOLD if is_cur else Color(saccent.r, saccent.g, saccent.b, 0.68)
		var bg := Color(0.15, 0.21, 0.31, 0.98) if is_cur else Color(0.08, 0.13, 0.21, 0.92)
		sbtn.add_theme_stylebox_override("normal", make_card_style(bg, border, 4 if is_cur else 3, 2 if is_cur else 1, 8, 10, 6))
		sbtn.add_theme_color_override("font_color", COLOR_GOLD if is_cur else COLOR_TEXT_MAIN)

	if _hub_button != null:
		var hub_cur := cur_path == HUB_SCENE
		_hub_button.add_theme_stylebox_override(
			"normal",
			make_card_style(
				Color(0.16, 0.15, 0.10, 0.96) if hub_cur else Color(0.10, 0.12, 0.18, 0.94),
				COLOR_GOLD if hub_cur else COLOR_GOLD_BORDER,
				4 if hub_cur else 3,
				2 if hub_cur else 1,
				8,
				10,
				6
			)
		)
		_hub_button.add_theme_color_override("font_color", COLOR_GOLD)


func _update_jump_indicator() -> void:
	if _jump_buffer.length() == 0:
		_set_jump_status("编号：__（输入 01~15）", COLOR_GOLD)
	elif _jump_buffer.length() == 1:
		_set_jump_status("编号：%s_（再输 1 位或 Enter）" % _jump_buffer, COLOR_GOLD)


func _set_jump_status(text: String, color: Color) -> void:
	if _jump_label == null:
		return
	_jump_label.text = text
	_jump_label.add_theme_color_override("font_color", color)


func _get_current_scene_path() -> String:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return ""
	return tree.current_scene.scene_file_path


## 将窗口设为当前默认半屏的 2 倍宽高（4 倍像素量），并居中避免遮挡 Dock / 菜单栏；配合 0.5x 3D 渲染依然流畅
func apply_half_screen_window() -> void:
	var screen_idx := DisplayServer.window_get_current_screen()
	var screen_size := DisplayServer.screen_get_size(screen_idx)
	var usable_rect := DisplayServer.screen_get_usable_rect(screen_idx)
	if screen_size.x <= 0 or screen_size.y <= 0:
		return
	var target_size := Vector2i(maxi(960, screen_size.x), maxi(540, screen_size.y))
	if usable_rect.size.x > 0 and usable_rect.size.y > 0:
		target_size.x = mini(target_size.x, usable_rect.size.x)
		target_size.y = mini(target_size.y, usable_rect.size.y)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(target_size)
	var target_pos := usable_rect.position + (usable_rect.size - target_size) / 2
	DisplayServer.window_set_position(target_pos)


## Alt+Enter 一键切换全屏 / 半屏窗口（不与 F1~F12 原型键冲突）
func toggle_fullscreen() -> void:
	var cur := DisplayServer.window_get_mode()
	if cur == DisplayServer.WINDOW_MODE_FULLSCREEN or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		apply_half_screen_window()
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


## 安全切换场景（关闭选单、强制解除暂停并恢复可能被短顿帧改低的 time_scale）。
func switch_to(scene_path: String) -> void:
	if not is_scene_built(scene_path):
		push_warning("SceneSwitcher: scene not found: %s" % scene_path)
		return
	var was_open := _overlay_open
	_close_overlay(false)
	var tree := get_tree()
	if tree != null:
		tree.paused = false
	Engine.time_scale = 1.0
	if was_open and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if tree != null:
		tree.change_scene_to_file(scene_path)
