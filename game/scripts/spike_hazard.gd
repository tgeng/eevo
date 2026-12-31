class_name SpikeHazard
extends Area3D

## 尖刺坑：碰触立刻触发 0.35s 无损闪光秒复活（D-06）


func _ready() -> void:
	add_to_group(&"spike_hazards")
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group(&"player") and body.has_method("hit_spike"):
		body.call("hit_spike")
