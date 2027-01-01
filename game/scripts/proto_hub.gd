extends Control

## eevo 原型试玩总菜单（G+E 暖金墨青双列配色）
## 打开 Godot 即可一键进入全部 11 个可玩原型（含 7 个特色 Boss 战），随时按 F1~F7 / F9~F12 秒切，F8 回本菜单。

const ENTRIES: Array[Dictionary] = [
	{
		"key": "F1",
		"title": "F1 · 8 键动作与三态/棘刺墙游乐场",
		"desc": "A 跳/飘/水母 · B 黑铁球 · X 鞭击/pogo · Y 敲钟 · RT 拉环/磁吸 · LB 0耗弹反/时停 · LT 大招(N切)",
		"path": "res://scenes/playground.tscn",
		"accent": Color(0.95, 0.78, 0.34),
	},
	{
		"key": "F2",
		"title": "F2 · 圆形飞船径向重力 · 自动转正",
		"desc": "1.0g→0.0g · 有重力镜头转正 · 0g 悬停回蓝 · T 断船偏移 · C 转正速度 · G 传送点",
		"path": "res://scenes/proto_radial_gravity.tscn",
		"accent": Color(0.46, 0.90, 0.94),
	},
	{
		"key": "F3",
		"title": "F3 · 增压 / 真空风扇 · 堵口防爆门",
		"desc": "双态大风扇(1/E) · 真空零升力 · 通风管 B 堵口弹射(2) · 破口漏气防爆门(3/E)",
		"path": "res://scenes/proto_vacuum_fan.tscn",
		"accent": Color(0.96, 0.56, 0.24),
	},
	{
		"key": "F4",
		"title": "F4 · 翡翠温室 2 分钟 G+E 切片",
		"desc": "敲钟哑钟桥 · D-40 挡边战斗区 · 脆/橙墙弹球 · RT 拉环磁吸 · 拿钥匙开门通关",
		"path": "res://scenes/proto_greenhouse_slice.tscn",
		"accent": Color(0.44, 0.88, 0.62),
	},
	{
		"key": "F5",
		"title": "F5 · Boss #1 原版「弹珠试航碗」",
		"desc": "底/斜橙墙破铜箍瓷盖 · LB 弹反震开铁闸翻肚皮 · D-60 反吐秒碎 · 谢幕摊铲成坡",
		"path": "res://scenes/proto_boss_beetle.tscn",
		"accent": Color(0.92, 0.50, 0.24),
	},
	{
		"key": "F6",
		"title": "F6 · Boss #1 弹球大厅(40机关+3长轨炮)",
		"desc": "按B+初速才弹 · B+LB 唯一打Boss弹射(18HP封顶) · 3条发光长轨时停人肉重炮 · 100HP 8招",
		"path": "res://scenes/proto_boss_pinball_whitebox.tscn",
		"accent": Color(0.35, 0.95, 1.0),
	},
	{
		"key": "F7",
		"title": "F7 · A4 星盘司球翁（0.0g 失重台球）",
		"desc": "与 F6 一疯一静 · D-60 真时停 2 次反库虚线 · 彩玉 8/12 HP · 清完黑 8 核爆 20 HP",
		"path": "res://scenes/proto_boss_billiards.tscn",
		"accent": Color(0.28, 0.86, 0.72),
	},
	{
		"key": "F9",
		"title": "F9 · A1 算筹翻盘柜（垂直四子棋旋转）",
		"desc": "横竖斜 4 连 12 HP · 整厅 90°/180° 顺滑转屏重落多米诺连消 · G 手动翻盘",
		"path": "res://scenes/proto_boss_connect4.tscn",
		"accent": Color(0.96, 0.68, 0.26),
	},
	{
		"key": "F10",
		"title": "F10 · C-06/W-1 测绘铜蟹（实时扫雷）",
		"desc": "10×6 砸 0 BFS 连掀 · Y 红旗+真空声呐 · LB 哑钟拆雷时停反吐 · B+LB 踹王入雷阵",
		"path": "res://scenes/proto_boss_minesweeper.tscn",
		"accent": Color(0.95, 0.42, 0.38),
	},
	{
		"key": "F11",
		"title": "F11 · W-3 千骨牌督工（96 块多米诺）",
		"desc": "X/J 拍立缺口 · Y 敲钟切道闸 · B+LB 撞首牌百连倒 · 末段 4t 锚牌 18 HP 砸扁",
		"path": "res://scenes/proto_boss_domino.tscn",
		"accent": Color(0.88, 0.74, 0.32),
	},
	{
		"key": "F12",
		"title": "F12 · W-2 双爪夹宝机（港机抓娃娃）",
		"desc": "砸红钮友军巨爪拎 Boss 上 12m 狂踹丢熔槽 14 HP · B+LB 弹飞赤红敌爪",
		"path": "res://scenes/proto_boss_claw.tscn",
		"accent": Color(0.42, 0.80, 0.98),
	},
]

@onready var list_box: GridContainer = $Center/Panel/VBox/ListBox
@onready var footer_label: Label = $Center/Panel/VBox/Footer


func _ready() -> void:
	var sys_font := SystemFont.new()
	sys_font.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])
	_apply_font_recursive(self, sys_font)

	for entry in ENTRIES:
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(545, 72)
		var style_normal := StyleBoxFlat.new()
		style_normal.bg_color = Color(0.08, 0.13, 0.21, 0.92)
		style_normal.border_width_left = 5
		style_normal.border_width_top = 1
		style_normal.border_width_right = 1
		style_normal.border_width_bottom = 1
		style_normal.border_color = entry["accent"] as Color
		style_normal.corner_radius_top_left = 8
		style_normal.corner_radius_top_right = 8
		style_normal.corner_radius_bottom_right = 8
		style_normal.corner_radius_bottom_left = 8
		style_normal.content_margin_left = 14
		style_normal.content_margin_right = 14
		style_normal.content_margin_top = 8
		style_normal.content_margin_bottom = 8

		var style_hover := style_normal.duplicate() as StyleBoxFlat
		style_hover.bg_color = Color(0.13, 0.20, 0.30, 0.98)
		style_hover.border_width_left = 8
		style_hover.border_width_top = 2
		style_hover.border_width_right = 2
		style_hover.border_width_bottom = 2

		btn.add_theme_stylebox_override("normal", style_normal)
		btn.add_theme_stylebox_override("hover", style_hover)
		btn.add_theme_stylebox_override("focus", style_hover)
		btn.add_theme_stylebox_override("pressed", style_hover)
		btn.add_theme_font_override("font", sys_font)
		btn.add_theme_font_size_override("font_size", 14)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.text = "%s\n%s" % [entry["title"], entry["desc"]]
		btn.add_theme_color_override("font_color", Color(0.95, 0.95, 0.92))
		var target_path: String = entry["path"]
		btn.pressed.connect(func() -> void:
			Engine.time_scale = 1.0
			get_tree().change_scene_to_file(target_path)
		)
		list_box.add_child(btn)

	if footer_label != null:
		footer_label.text = "任意场景按 F1~F7 / F9~F12 秒切原型，按 F8 返回本菜单 ｜ Python 随机地图：python3 tools/seed_gen_poc/generator.py --seed eevo-demo-1"


func _apply_font_recursive(node: Node, font: Font) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", font)
	elif node is Button:
		(node as Button).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
