class_name SliceGate
extends StaticBody3D

## 熔金翡翠圣殿门（SliceGate）
## 未拿到温室钥时挡住去路，靠近会给出提示；
## 拿到温室钥后自动解锁（关闭阻挡碰撞 + 门扇升起打开 + 圣殿金光常亮）。

signal unlocked(gate: SliceGate)
signal locked_bumped(gate: SliceGate)

@export var required_key_id: String = "greenhouse_key"

var is_open: bool = false
var has_key_available: bool = false

var _collider: CollisionShape3D
var _door_panel: Node3D
var _lock_emblem: Node3D
var _unlock_area: Area3D
var _gate_light: OmniLight3D
var _door_base_pos: Vector3 = Vector3.ZERO
var _bump_cooldown: float = 0.0
var _open_tween: Tween


func _ready() -> void:
	add_to_group(&"slice_gates")
	_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_door_panel = get_node_or_null("VisualRoot/DoorPanel") as Node3D
	_lock_emblem = get_node_or_null("VisualRoot/LockEmblem") as Node3D
	_unlock_area = get_node_or_null("UnlockArea") as Area3D
	_gate_light = get_node_or_null("GateLight") as OmniLight3D
	if _door_panel != null:
		_door_base_pos = _door_panel.position
	if _unlock_area != null:
		_unlock_area.body_entered.connect(_on_unlock_area_entered)
	_apply_locked_visual()


func _process(delta: float) -> void:
	if _bump_cooldown > 0.0:
		_bump_cooldown = maxf(0.0, _bump_cooldown - delta)
	if not is_open and _lock_emblem != null:
		_lock_emblem.rotation.z += delta * 0.9


## 当玩家拿到温室钥时调用，立即解锁大门并展开通往终点圣殿的道路
func set_key_available(available: bool) -> void:
	has_key_available = available
	if available and not is_open:
		unlock()


## 打开大门：禁用阻挡碰撞并播放平滑升起动画
func unlock() -> void:
	if is_open:
		return
	is_open = true
	if _collider != null:
		_collider.set_deferred("disabled", true)

	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_open_tween = create_tween()
	_open_tween.set_parallel(true)

	if _door_panel != null:
		_open_tween.tween_property(_door_panel, "position", _door_base_pos + Vector3(0.0, 4.6, 0.0), 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_open_tween.tween_property(_door_panel, "scale:y", 0.12, 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _lock_emblem != null:
		_open_tween.tween_property(_lock_emblem, "scale", Vector3(1.8, 1.8, 1.8), 0.28)
		_open_tween.chain().tween_callback(func() -> void:
			if _lock_emblem != null:
				_lock_emblem.visible = false
		)
	if _gate_light != null:
		_gate_light.light_color = Color(0.42, 0.98, 0.74)
		_gate_light.light_energy = 2.4

	unlocked.emit(self)


## 按 R 重玩时关回大门并恢复锁徽记
func reset_gate() -> void:
	is_open = false
	has_key_available = false
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	if _collider != null:
		_collider.disabled = false
	if _door_panel != null:
		_door_panel.position = _door_base_pos
		_door_panel.scale = Vector3.ONE
		_door_panel.visible = true
	if _lock_emblem != null:
		_lock_emblem.visible = true
		_lock_emblem.scale = Vector3.ONE
	_apply_locked_visual()


func _apply_locked_visual() -> void:
	if _gate_light != null:
		_gate_light.light_color = Color(1.0, 0.74, 0.26)
		_gate_light.light_energy = 1.4


func _on_unlock_area_entered(body: Node3D) -> void:
	if not body.is_in_group(&"player") or is_open:
		return
	if has_key_available:
		unlock()
	elif _bump_cooldown <= 0.0:
		_bump_cooldown = 1.8
		locked_bumped.emit(self)
