extends Node3D

## eevo 极简启动验证场景脚本
## 用途：确认 Godot 4.8 工程、3D XY 平面相机、深色暖光环境与 D-31 双端键位均正常工作。

# 按照 D-62 锁定的全部输入动作列表（名称必须与 project.godot 中 [input] 完全一致）
const ACTION_DESCRIPTIONS: Array[Dictionary] = [
	{"name": &"move_left", "label": "向左移动", "keys": "左摇杆左 / 十字左 / A / ←"},
	{"name": &"move_right", "label": "向右移动", "keys": "左摇杆右 / 十字右 / D / →"},
	{"name": &"move_up", "label": "向上移动", "keys": "左摇杆上 / 十字上 / W / ↑"},
	{"name": &"move_down", "label": "向下移动", "keys": "左摇杆下 / 十字下 / S / ↓"},
	{"name": &"jump_glide", "label": "跳 / 开伞 / 水母", "keys": "手柄 A / Space"},
	{"name": &"iron_ball", "label": "黑铁球（独立重态 · 滚斜坡 · 三态撞墙 · 堵通风口）", "keys": "手柄 B / F"},
	{"name": &"attack", "label": "红围巾三向鞭击（0 耗蓝 · 空中下劈弹跳）", "keys": "手柄 X / J"},
	{"name": &"chime", "label": "敲钟（免费 0 耗蓝）", "keys": "手柄 Y / K"},
	{"name": &"tether_magnet", "label": "拉环 / 磁吸智能二合一（黄铜把手直拉 · 导磁/铁墙倒走）", "keys": "手柄 RT / U"},
	{"name": &"ultimate", "label": "爆槽大招（耗 1 格爆槽，N 键切 4 种）", "keys": "手柄 LT / Q"},
	{"name": &"bell_tuck", "label": "缩钟 / 弹反 / 哑钟（铁球态与棘刺墙必按 LB 弹反！）", "keys": "手柄 LB / L"},
	{"name": &"dash_jet", "label": "冲刺 / 喷气（LB+RB=缩钟弹反冲刺 · B+RB=铁球喷气）", "keys": "手柄 RB / Shift"},
	{"name": &"pause", "label": "暂停 / 退出（连按两次退出）", "keys": "手柄 Start / Esc"},
]

const COLOR_IDLE := Color(0.78, 0.83, 0.90, 1.0)
const COLOR_ACTIVE := Color(0.95, 0.72, 0.24, 1.0) # 暖金色高亮，方便一眼看清触发状态

@onready var eevo_placeholder: Node3D = $EevoPlaceholder
@onready var action_list_box: VBoxContainer = $HUD/Margin/Panel/VBox/ActionList
@onready var status_label: Label = $HUD/Margin/Panel/VBox/StatusLabel

var _action_labels: Dictionary = {}
var _elapsed_time: float = 0.0
var _quit_confirm_timer: float = 0.0
var _base_eevo_pos: Vector3 = Vector3.ZERO


func _ready() -> void:
	_base_eevo_pos = eevo_placeholder.position
	_build_action_rows()
	_refresh_input_hud()


func _process(delta: float) -> void:
	_elapsed_time += delta
	if _quit_confirm_timer > 0.0:
		_quit_confirm_timer = maxf(0.0, _quit_confirm_timer - delta)
		if _quit_confirm_timer == 0.0:
			status_label.text = "当前状态：空白准备就绪（按任意键可验证响应，连按两次 Esc / Start 退出）"

	# 仅作极简呼吸与轻微输入反馈，不涉及正式物理系统（正式系统采用自定义径向重力，非 Y 轴死重力）
	var move_vec := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var hover_offset := Vector3(move_vec.x * 0.35, -move_vec.y * 0.35 + sin(_elapsed_time * 2.0) * 0.08, 0.0)
	eevo_placeholder.position = _base_eevo_pos + hover_offset
	eevo_placeholder.rotation.z = lerpf(eevo_placeholder.rotation.z, -move_vec.x * 0.14, minf(1.0, delta * 10.0))

	# 第一次按下 pause 仅点亮 HUD 方便测试；1.5 秒内再按一次才退出窗口
	if Input.is_action_just_pressed(&"pause"):
		if _quit_confirm_timer > 0.0:
			get_tree().quit()
			return
		_quit_confirm_timer = 1.5
		status_label.text = "已触发 pause！1.5 秒内再按一次 Esc / Start 即可退出"

	_refresh_input_hud()


## 动态生成键位列表标签，避免在 .tscn 中硬编码重复 UI 节点
func _build_action_rows() -> void:
	for entry in ACTION_DESCRIPTIONS:
		var action_name: StringName = entry["name"]
		var row := Label.new()
		row.text = _format_row_text(entry, false)
		row.add_theme_font_size_override("font_size", 15)
		row.add_theme_color_override("font_color", COLOR_IDLE)
		action_list_box.add_child(row)
		_action_labels[action_name] = row


## 每帧刷新高亮颜色与状态标记，让手柄与键盘测试结果即时可见
func _refresh_input_hud() -> void:
	for entry in ACTION_DESCRIPTIONS:
		var action_name: StringName = entry["name"]
		var row: Label = _action_labels[action_name]
		var is_pressed := Input.is_action_pressed(action_name)
		row.text = _format_row_text(entry, is_pressed)
		row.add_theme_color_override("font_color", COLOR_ACTIVE if is_pressed else COLOR_IDLE)


func _format_row_text(entry: Dictionary, is_pressed: bool) -> String:
	var prefix := "▶ [已触发] " if is_pressed else "   [待命]   "
	return "%s%s  |  %s（%s）" % [prefix, String(entry["name"]), entry["label"], entry["keys"]]
