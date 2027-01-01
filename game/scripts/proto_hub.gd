extends Control

## eevo 原型试玩总菜单（G+E 暖金墨青配色）
## 直接复用 SceneSwitcher.BOSS_ROSTER 与 SceneSwitcher.SANDBOX_ROSTER 作为单一真相源。

const FOOTER_TEXT: String = "任意场景按 ` 呼出快速选单（支持输入编号 01~15）｜ F1~F7/F9~F12 秒切 ｜ F8 回本菜单 ｜ Alt+Enter 全屏"

@onready var boss_section_label: Label = $Scroll/Center/Margin/Panel/VBox/BossSectionLabel
@onready var boss_grid: GridContainer = $Scroll/Center/Margin/Panel/VBox/BossGrid
@onready var sandbox_section_label: Label = $Scroll/Center/Margin/Panel/VBox/SandboxSectionLabel
@onready var sandbox_grid: GridContainer = $Scroll/Center/Margin/Panel/VBox/SandboxGrid
@onready var footer_label: Label = $Scroll/Center/Margin/Panel/VBox/Footer


func _ready() -> void:
	var sys_font := SceneSwitcher.create_cjk_font()
	_apply_font_recursive(self, sys_font)

	var built_boss_count := 0
	for entry in SceneSwitcher.BOSS_ROSTER:
		var built := SceneSwitcher.is_scene_built(str(entry["path"]))
		if built:
			built_boss_count += 1
		boss_grid.add_child(_create_boss_card(entry, built, sys_font))

	if boss_section_label != null:
		boss_section_label.text = "Boss 战原型（01~15 · 已实装 %d/%d）" % [built_boss_count, SceneSwitcher.BOSS_ROSTER.size()]

	for entry in SceneSwitcher.SANDBOX_ROSTER:
		var built := SceneSwitcher.is_scene_built(str(entry["path"]))
		sandbox_grid.add_child(_create_sandbox_card(entry, built, sys_font))

	if sandbox_section_label != null:
		sandbox_section_label.text = "基础沙盒与原型（F1~F5）"

	if footer_label != null:
		footer_label.text = FOOTER_TEXT


func _create_boss_card(entry: Dictionary, built: bool, font: Font) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(510, 82)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.disabled = not built

	var accent := entry["accent"] as Color
	if built:
		var normal := SceneSwitcher.make_card_style(Color(0.08, 0.13, 0.21, 0.92), accent, 5, 1, 8, 14, 8)
		var hover := SceneSwitcher.make_card_style(Color(0.13, 0.20, 0.30, 0.98), accent, 8, 2, 8, 14, 8)
		btn.add_theme_stylebox_override("normal", normal)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("focus", hover)
		btn.add_theme_stylebox_override("pressed", hover)
	else:
		var dim := SceneSwitcher.make_card_style(Color(0.055, 0.082, 0.132, 0.65), Color(0.32, 0.40, 0.50, 0.35), 4, 1, 8, 14, 8)
		btn.add_theme_stylebox_override("disabled", dim)
		btn.add_theme_stylebox_override("normal", dim)

	var inner := VBoxContainer.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 14.0
	inner.offset_top = 8.0
	inner.offset_right = -12.0
	inner.offset_bottom = -8.0
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 3)
	btn.add_child(inner)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 8)
	inner.add_child(top_row)

	var title_lbl := Label.new()
	title_lbl.text = "%s · %s" % [str(entry["id"]), str(entry["name"])]
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.add_theme_font_override("font", font)
	title_lbl.add_theme_font_size_override("font_size", 16)
	title_lbl.add_theme_color_override(
		"font_color",
		Color(0.95, 0.95, 0.92) if built else Color(0.62, 0.68, 0.75, 0.8)
	)
	top_row.add_child(title_lbl)

	var tag_lbl := Label.new()
	tag_lbl.text = str(entry["tag"]) if built else "%s · 待实装" % str(entry["tag"])
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_lbl.add_theme_font_override("font", font)
	tag_lbl.add_theme_font_size_override("font_size", 12)
	tag_lbl.add_theme_color_override(
		"font_color",
		accent if built else Color(0.86, 0.62, 0.36, 0.78)
	)
	top_row.add_child(tag_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = str(entry["desc"])
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_lbl.add_theme_font_override("font", font)
	desc_lbl.add_theme_font_size_override("font_size", 12)
	desc_lbl.add_theme_color_override(
		"font_color",
		Color(0.72, 0.80, 0.88) if built else Color(0.48, 0.56, 0.64, 0.75)
	)
	inner.add_child(desc_lbl)

	if built:
		var target_path := str(entry["path"])
		btn.pressed.connect(func() -> void:
			SceneSwitcher.switch_to(target_path)
		)
	return btn


func _create_sandbox_card(entry: Dictionary, built: bool, font: Font) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(301, 108)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.disabled = not built

	var accent := entry["accent"] as Color
	var normal := SceneSwitcher.make_card_style(Color(0.08, 0.13, 0.21, 0.92), accent, 4, 1, 8, 12, 8)
	var hover := SceneSwitcher.make_card_style(Color(0.13, 0.20, 0.30, 0.98), accent, 7, 2, 8, 12, 8)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", hover)

	var inner := VBoxContainer.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 12.0
	inner.offset_top = 8.0
	inner.offset_right = -10.0
	inner.offset_bottom = -8.0
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 4)
	btn.add_child(inner)

	var title_lbl := Label.new()
	title_lbl.text = "%s · %s" % [str(entry["key_label"]), str(entry["name"])]
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.add_theme_font_override("font", font)
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", accent)
	inner.add_child(title_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = str(entry["desc"])
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_lbl.add_theme_font_override("font", font)
	desc_lbl.add_theme_font_size_override("font_size", 11)
	desc_lbl.add_theme_color_override("font_color", Color(0.78, 0.85, 0.91))
	inner.add_child(desc_lbl)

	if built:
		var target_path := str(entry["path"])
		btn.pressed.connect(func() -> void:
			SceneSwitcher.switch_to(target_path)
		)
	return btn


func _apply_font_recursive(node: Node, font: Font) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", font)
	elif node is Button:
		(node as Button).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
