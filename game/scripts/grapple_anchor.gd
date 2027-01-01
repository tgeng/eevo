class_name GrappleAnchor
extends Node3D

## 黄铜抓钩把手（Track E / D-41）
## - 供 eevo 的朱砂红围巾（X / J）抓钩荡秋千，0 耗蓝（力竭时仍可使用）
## - 无物理碰撞体，主角可自由穿行不卡位
## - 靠近进入抓钩范围时亮起青金锁定准星，明确提示「此刻按 RT/U 会拉谁」

@export var ring_radius: float = 0.42
@export var ring_color: Color = Color(0.95, 0.74, 0.28)
@export var gem_color: Color = Color(0.28, 0.92, 0.88)

var _is_targeted: bool = false
var _anim_time: float = 0.0
var _ring_mat: StandardMaterial3D
var _gem_pivot: Node3D
var _reticle_root: Node3D
var _reticle_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group(&"grapple_anchors")
	_build_visuals()
	_apply_target_visuals()


func _process(delta: float) -> void:
	_anim_time += delta
	if _gem_pivot != null:
		_gem_pivot.rotation.z = sin(_anim_time * 1.8) * 0.18 + PI * 0.25
	if _reticle_root != null and _is_targeted:
		var pulse: float = 1.0 + 0.12 * sin(_anim_time * 9.0)
		_reticle_root.scale = Vector3(pulse, pulse, 1.0)
		_reticle_root.rotation.z += delta * 1.8


## 设置当前是否被 eevo 抓钩准星锁定
func set_targeted(active: bool) -> void:
	if _is_targeted == active:
		return
	_is_targeted = active
	_apply_target_visuals()


func is_targeted() -> bool:
	return _is_targeted


func _apply_target_visuals() -> void:
	if _reticle_root != null:
		_reticle_root.visible = _is_targeted
		if not _is_targeted:
			_reticle_root.scale = Vector3.ONE
	if _ring_mat != null:
		if _is_targeted:
			_ring_mat.emission = Color(1.0, 0.84, 0.34)
			_ring_mat.emission_energy_multiplier = 1.65
		else:
			_ring_mat.emission = Color(0.88, 0.66, 0.22)
			_ring_mat.emission_energy_multiplier = 0.55
	if _reticle_mat != null:
		_reticle_mat.emission_energy_multiplier = 2.6 if _is_targeted else 1.2


func _build_visuals() -> void:
	if get_node_or_null("RingPivot") != null:
		return

	var pivot := Node3D.new()
	pivot.name = "RingPivot"
	add_child(pivot)

	# 后方暗铜固定柱（视觉上说明把手锚定在船体背景梁上）
	var stem := MeshInstance3D.new()
	stem.name = "MountStem"
	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.08
	stem_mesh.bottom_radius = 0.11
	stem_mesh.height = 0.52
	stem_mesh.radial_segments = 12
	stem.mesh = stem_mesh
	stem.position = Vector3(0.0, 0.28, -0.18)
	var stem_mat := StandardMaterial3D.new()
	stem_mat.albedo_color = Color(0.32, 0.26, 0.18)
	stem_mat.metallic = 0.72
	stem_mat.roughness = 0.45
	stem.set_surface_override_material(0, stem_mat)
	pivot.add_child(stem)

	# 暖金黄铜抓环（绕 X 轴旋转 90° 使环孔正对相机 XY 平面）
	var ring := MeshInstance3D.new()
	ring.name = "BrassRing"
	var torus := TorusMesh.new()
	torus.inner_radius = ring_radius * 0.72
	torus.outer_radius = ring_radius
	torus.rings = 24
	torus.ring_segments = 12
	ring.mesh = torus
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = ring_color
	_ring_mat.metallic = 0.82
	_ring_mat.roughness = 0.28
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(0.88, 0.66, 0.22)
	_ring_mat.emission_energy_multiplier = 0.55
	ring.set_surface_override_material(0, _ring_mat)
	pivot.add_child(ring)

	# 中央青色小晶石（与船体导磁/能量视觉语言统一）
	_gem_pivot = Node3D.new()
	_gem_pivot.name = "GemPivot"
	pivot.add_child(_gem_pivot)

	var gem := MeshInstance3D.new()
	gem.name = "CenterGem"
	var gem_mesh := BoxMesh.new()
	gem_mesh.size = Vector3(0.22, 0.22, 0.14)
	gem.mesh = gem_mesh
	var gem_mat := StandardMaterial3D.new()
	gem_mat.albedo_color = gem_color
	gem_mat.roughness = 0.18
	gem_mat.emission_enabled = true
	gem_mat.emission = gem_color
	gem_mat.emission_energy_multiplier = 1.9
	gem.set_surface_override_material(0, gem_mat)
	_gem_pivot.add_child(gem)

	# 锁定准星环（平时隐藏，靠近且成为最佳抓钩目标时亮起脉冲）
	_reticle_root = Node3D.new()
	_reticle_root.name = "TargetReticle"
	_reticle_root.visible = false
	add_child(_reticle_root)

	_reticle_mat = StandardMaterial3D.new()
	_reticle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_reticle_mat.albedo_color = Color(1.0, 0.88, 0.36, 0.92)
	_reticle_mat.emission_enabled = true
	_reticle_mat.emission = Color(1.0, 0.84, 0.28)
	_reticle_mat.emission_energy_multiplier = 2.6

	var reticle_ring := MeshInstance3D.new()
	reticle_ring.name = "ReticleRing"
	var r_torus := TorusMesh.new()
	r_torus.inner_radius = ring_radius * 1.42
	r_torus.outer_radius = ring_radius * 1.56
	r_torus.rings = 28
	r_torus.ring_segments = 10
	reticle_ring.mesh = r_torus
	reticle_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	reticle_ring.set_surface_override_material(0, _reticle_mat)
	_reticle_root.add_child(reticle_ring)

	# 四角小指针（强化锁定感）
	var tick_mesh := BoxMesh.new()
	tick_mesh.size = Vector3(0.18, 0.07, 0.06)
	for i in range(4):
		var tick := MeshInstance3D.new()
		tick.mesh = tick_mesh
		var angle: float = float(i) * PI * 0.5
		var rad: float = ring_radius * 1.72
		tick.position = Vector3(cos(angle) * rad, sin(angle) * rad, 0.04)
		tick.rotation = Vector3(0.0, 0.0, angle)
		tick.set_surface_override_material(0, _reticle_mat)
		_reticle_root.add_child(tick)
