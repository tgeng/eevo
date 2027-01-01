extends Control

## eevo 原型试玩总菜单（G+E 暖金墨青配色）
## 打开 Godot 按 F5 即可一键进入 6 个可玩场景，或随时按 F1~F6 / F8 快速切换。

const ENTRIES: Array[Dictionary] = [
	{
		"key": "F1",
		"title": "F1 · 基础动作与三态/棘刺墙游乐场（D-62/D-63 八键零冲突）",
		"desc": "A/Space 跳/开伞/水母 · B/F 黑铁球 · X/J 三向鞭击(下劈弹跳) · Y/K 敲钟 · RT/U 拉环/磁吸 · LT/Q 大招(N切) · LB/L 弹反吞弹/哑钟 · RB/Shift 冲刺/喷气",
		"path": "res://scenes/playground.tscn",
		"accent": Color(0.95, 0.78, 0.34),
	},
	{
		"key": "F2",
		"title": "F2 · 圆形飞船径向重力 · 画面自动转正 · 断船重心偏移（A）",
		"desc": "外圈 1.0g → 中环 → 内环微重 → 核心 0.0g · 有重力镜头丝滑转正 · 0g 悬停静回蓝 · T 切换完好/断裂偏移 · C 调转正速度 · G 传送测试点",
		"path": "res://scenes/proto_radial_gravity.tscn",
		"accent": Color(0.46, 0.90, 0.94),
	},
	{
		"key": "F3",
		"title": "F3 · 增压 / 真空大风扇 · 通风管堵口 · 破口漏气防爆门（B）",
		"desc": "双态大风扇(1/E) · 真空开伞零升力下坠 · 失压通风管 B/F 铁球堵口憋压弹射(2) · 船破漏气吸风与双面防爆门复压(3/E) · 太空硬边界",
		"path": "res://scenes/proto_vacuum_fan.tscn",
		"accent": Color(0.96, 0.56, 0.24),
	},
	{
		"key": "F4",
		"title": "F4 · 「翡翠温室」2 分钟 G+E 垂直切片小关卡（C）",
		"desc": "敲钟哑钟桥(Y/LB) · 带 D-40 左右挡边的战斗区(X/J 鞭击) · 脆墙/橙墙弹球(B/F · B+RB) · RT/U 拉环磁吸倒走 · 拿温室钥匙开门通关",
		"path": "res://scenes/proto_greenhouse_slice.tscn",
		"accent": Color(0.44, 0.88, 0.62),
	},
	{
		"key": "F5",
		"title": "F5 · #1 Boss「铆钉滚筒兽」· 赤铜试航弹射厅（弹珠试航碗）",
		"desc": "底/斜橙墙弹球破铜箍瓷盖 · LB 弹反叮铃冲刺震开铁闸撞墙翻肚皮 · D-60 吞火星弹 360° 反吐秒破盖 · 翻肚皮 B/F 重砸 6 伤 + X/J 尾刀 · R 秒重打",
		"path": "res://scenes/proto_boss_beetle.tscn",
		"accent": Color(0.92, 0.50, 0.24),
	},
	{
		"key": "F6",
		"title": "F6 · #1 Boss「双向弹球狂欢白盒」· 双层弹反对比版（F5 vs F6）",
		"desc": "单按 LB 轻弹反(0 耗蓝/力竭可用) · B+LB 重钟爆飞双球 · 3 颗五声音阶撞柱 · Y 拍底槽黄铜拨板(0.15s) · 顶棚 JACKPOT 大奖钟 · R 秒重打",
		"path": "res://scenes/proto_boss_pinball_whitebox.tscn",
		"accent": Color(0.35, 0.95, 1.0),
	},
]

@onready var list_box: VBoxContainer = $Center/Panel/VBox/ListBox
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
		btn.custom_minimum_size = Vector2(960, 74)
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
		style_normal.content_margin_left = 20
		style_normal.content_margin_right = 20
		style_normal.content_margin_top = 12
		style_normal.content_margin_bottom = 12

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
		btn.add_theme_font_size_override("font_size", 18)
		btn.text = "%s\n%s" % [entry["title"], entry["desc"]]
		btn.add_theme_color_override("font_color", Color(0.95, 0.95, 0.92))
		var target_path: String = entry["path"]
		btn.pressed.connect(func() -> void:
			Engine.time_scale = 1.0
			get_tree().change_scene_to_file(target_path)
		)
		list_box.add_child(btn)

	if footer_label != null:
		footer_label.text = "任意场景中随时按 F1~F6 秒切原型（F5 vs F6 对比 Boss），按 F8 返回本菜单 ｜ Python 随机地图测试：python3 tools/seed_gen_poc/generator.py --seed eevo-demo-1"


func _apply_font_recursive(node: Node, font: Font) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", font)
	elif node is Button:
		(node as Button).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
