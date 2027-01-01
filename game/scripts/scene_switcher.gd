extends Node

## 全局原型快速切换器（Autoload）
## 随时按 F1~F7 / F9~F12 直达任一可玩场景，按 F8 返回原型总菜单；不影响 Esc 退出或各场景自有键位。

const HUB_SCENE: String = "res://scenes/proto_hub.tscn"
const SCENE_MAP: Dictionary = {
	KEY_F1: "res://scenes/playground.tscn",
	KEY_F2: "res://scenes/proto_radial_gravity.tscn",
	KEY_F3: "res://scenes/proto_vacuum_fan.tscn",
	KEY_F4: "res://scenes/proto_greenhouse_slice.tscn",
	KEY_F5: "res://scenes/proto_boss_beetle.tscn",
	KEY_F6: "res://scenes/proto_boss_pinball_whitebox.tscn",
	KEY_F7: "res://scenes/proto_boss_billiards.tscn",
	KEY_F8: HUB_SCENE,
	KEY_F9: "res://scenes/proto_boss_connect4.tscn",
	KEY_F10: "res://scenes/proto_boss_minesweeper.tscn",
	KEY_F11: "res://scenes/proto_boss_domino.tscn",
	KEY_F12: "res://scenes/proto_boss_claw.tscn",
}


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	apply_half_screen_window()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.physical_keycode == KEY_ENTER and ke.alt_pressed:
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if SCENE_MAP.has(ke.physical_keycode):
		var target_path: String = SCENE_MAP[ke.physical_keycode]
		switch_to(target_path)
		get_viewport().set_input_as_handled()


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


## 安全切换场景（恢复可能被短顿帧改低的 time_scale）
func switch_to(scene_path: String) -> void:
	Engine.time_scale = 1.0
	var tree := get_tree()
	if tree != null:
		tree.change_scene_to_file(scene_path)
