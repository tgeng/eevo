extends Node3D

## #1 Boss「铆钉滚筒兽」赤铜试航弹射厅 总控脚本
## 负责串联主角、Boss、底橙墙弹簧活塞、P2 锁底铁闸（0.22m 间隙 + 防夹回弹）、
## 右出口闸栏与战后永久铁铲跳坡、脱战/存档钟保护、镜头切换与简洁 Boss HUD。

const SHUTTER_L_RETRACTED := Vector3(-10.442, -1.876, 0.0)
const SHUTTER_L_ACTIVE := Vector3(-10.442, 1.524, 0.0)
const SHUTTER_R_RETRACTED := Vector3(10.442, -1.876, 0.0)
const SHUTTER_R_ACTIVE := Vector3(10.442, 1.524, 0.0)

const GATE_CLOSED_Y: float = 4.87
const GATE_OPEN_Y: float = -1.60

const CAM_FIGHT_POS := Vector3(0.0, 3.8, 19.2)
const CAM_FOYER_POS := Vector3(-13.8, 4.4, 18.0)
const CAM_BALCONY_POS := Vector3(10.8, 4.2, 18.4)

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossRollerBeetle = $BossRollerBeetle
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime

@onready var orange_l: WallSurface = $Geometry/OrangeGround_L
@onready var orange_r: WallSurface = $Geometry/OrangeGround_R
@onready var piston_l: Node3D = $Geometry/PistonVisual_L
@onready var piston_r: Node3D = $Geometry/PistonVisual_R
@onready var shutter_l: WallSurface = $Geometry/ClampShutter_L
@onready var shutter_r: WallSurface = $Geometry/ClampShutter_R
@onready var right_exit_gate: StaticBody3D = $Geometry/RightExitGate
@onready var plow_ramp_body: StaticBody3D = $Geometry/PlowRampBody

@onready var wake_trigger: Area3D = $Triggers/WakeTrigger
@onready var escape_trigger: Area3D = $Triggers/EscapeTrigger
@onready var plaque_trigger: Area3D = $Triggers/PlaqueTrigger
@onready var plaque_label: Label3D = $WorldProps/PlaquePopup
@onready var save_bell: SaveBell = $Interactables/SaveBell
@onready var energy_orb: EnergyOrb = $Interactables/EnergyOrb_Center
@onready var reward_star: StarPickup = $Interactables/RightPostReward
@onready var dust_root: Node3D = $Atmosphere/DustMotes
@onready var bg_ring_a: Node3D = $Atmosphere/BgGoldRingA
@onready var bg_ring_b: Node3D = $Atmosphere/BgGoldRingB

# HUD 节点
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_panel: PanelContainer = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBorder
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBorder/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var power_badge: Label = $HUD/TopLeft/Panel/VBox/PowerBadge
@onready var overcharge_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/OverchargeRow/Slots
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeRow/OverchargeText
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel

@onready var boss_panel: PanelContainer = $HUD/BossBarWrap/Panel
@onready var boss_name_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/NameLabel
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_lid_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/LidIcons
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

var shutters_l_active: bool = false
var shutters_r_active: bool = false
var right_gate_open: bool = false
var plaque_visible: bool = false

var _shutter_timer: float = 0.0
var _toast_timer: float = 0.0
var _quit_confirm_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.15
var _hitstop_active: bool = false
var _hp_pips: Array[ColorRect] = []
var _energy_border_normal: StyleBoxFlat
var _energy_border_exhausted: StyleBoxFlat
var _piston_l_armed: bool = true
var _piston_r_armed: bool = true
var _dust_seeds: Array[Dictionary] = []
var _star_collected: bool = false


func _ready() -> void:
	_apply_cjk_system_font()
	_init_hud_styles()
	_build_hp_pips()
	_setup_dust_motes()

	player.audio_chime = audio_chime
	player.respawn_position = Vector3(-16.8, 3.82, 0.0)
	player.stats_changed.connect(_refresh_player_hud)
	player.state_feedback.connect(_show_toast)
	player.camera_shake_requested.connect(_on_camera_shake)
	player.hitstop_requested.connect(_on_hitstop)
	player.respawn_flash_requested.connect(_on_respawn_flash)

	boss.audio_chime = audio_chime
	boss.set_player_ref(player)
	boss.hp_changed.connect(_on_boss_hp_changed)
	boss.lid_changed.connect(_on_boss_lid_changed)
	boss.phase_changed.connect(_on_boss_phase_changed)
	boss.shutters_requested.connect(_on_shutters_requested)
	boss.shutter_slammed_open.connect(_on_shutter_slammed_open)
	boss.defeated_outro_started.connect(_on_boss_outro_started)
	boss.victory_ramp_ready.connect(_on_victory_ramp_ready)
	boss.boss_feedback.connect(_show_toast)
	boss.camera_shake_requested.connect(_on_camera_shake)
	boss.hitstop_requested.connect(_on_hitstop)

	if save_bell != null:
		save_bell.activated.connect(_on_save_bell_activated)
		save_bell.set_is_current(true)
	if reward_star != null:
		reward_star.collected.connect(_on_reward_collected)
	if wake_trigger != null:
		wake_trigger.body_entered.connect(_on_wake_trigger_entered)
	if escape_trigger != null:
		escape_trigger.body_entered.connect(_on_escape_trigger_entered)
	if plaque_trigger != null:
		plaque_trigger.body_entered.connect(func(b: Node3D) -> void:
			if b.is_in_group(&"player"):
				plaque_visible = true
		)
		plaque_trigger.body_exited.connect(func(b: Node3D) -> void:
			if b.is_in_group(&"player"):
				plaque_visible = false
		)
	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)

	_apply_shutter_state_immediate(false, false)
	_apply_gate_and_ramp_immediate(false)
	if plaque_label != null:
		plaque_label.modulate.a = 0.0

	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("赤铜试航弹射厅 · 向右跳入大厅唤醒「铆钉滚筒兽」！（F8 回总菜单）", Color(0.98, 0.84, 0.44))


func _physics_process(_delta: float) -> void:
	_check_escape_by_center()


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_shutters(delta)
	_update_pistons()
	_update_atmosphere(delta)

	if plaque_label != null:
		var target_a: float = 1.0 if plaque_visible else 0.0
		plaque_label.modulate.a = lerpf(plaque_label.modulate.a, target_a, minf(1.0, delta * 8.0))

	if boss != null and boss_state_label != null:
		boss_state_label.text = boss.get_state_label()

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
		if ke.pressed and not ke.echo and ke.physical_keycode == KEY_R:
			full_retry_reset()
			get_viewport().set_input_as_handled()


## 设置 P2 锁底铁闸（含防夹轻推回厅内！）
func set_shutters_active(active: bool, duration: float = 2.2) -> void:
	if active:
		_nudge_player_out_of_shutter_gap()
		shutters_l_active = true
		shutters_r_active = true
		_shutter_timer = duration
		_set_shutter_collision(shutter_l, true)
		_set_shutter_collision(shutter_r, true)
	else:
		shutters_l_active = false
		shutters_r_active = false
		_shutter_timer = 0.0
		_set_shutter_collision(shutter_l, false)
		_set_shutter_collision(shutter_r, false)
	boss.shutters_active_l = shutters_l_active
	boss.shutters_active_r = shutters_r_active


## 铁闸升起瞬间若玩家正夹在 0.22m 缝隙内，轻推回厅内防卡人
func _nudge_player_out_of_shutter_gap() -> void:
	if player == null or not is_instance_valid(player):
		return
	var px: float = player.global_position.x
	var py: float = player.global_position.y
	if py < 2.85:
		if px <= -9.90 and px >= -11.45:
			player.global_position.x = -9.45
			player.global_position.y = maxf(py, 0.65)
			player.velocity.x = maxf(player.velocity.x, 3.5)
			_show_toast("铁闸升起！已将你轻推回厅内", Color(1.0, 0.80, 0.34))
		elif px >= 9.90 and px <= 11.45:
			player.global_position.x = 9.45
			player.global_position.y = maxf(py, 0.65)
			player.velocity.x = minf(player.velocity.x, -3.5)
			_show_toast("铁闸升起！已将你轻推回厅内", Color(1.0, 0.80, 0.34))


func _update_shutters(delta: float) -> void:
	if _shutter_timer > 0.0:
		_shutter_timer -= delta
		if _shutter_timer <= 0.0:
			set_shutters_active(false, 0.0)
	if shutter_l != null:
		var target_l: Vector3 = SHUTTER_L_ACTIVE if shutters_l_active else SHUTTER_L_RETRACTED
		shutter_l.position = shutter_l.position.lerp(target_l, minf(1.0, delta * 14.0))
	if shutter_r != null:
		var target_r: Vector3 = SHUTTER_R_ACTIVE if shutters_r_active else SHUTTER_R_RETRACTED
		shutter_r.position = shutter_r.position.lerp(target_r, minf(1.0, delta * 14.0))


func _apply_shutter_state_immediate(left_on: bool, right_on: bool) -> void:
	shutters_l_active = left_on
	shutters_r_active = right_on
	_shutter_timer = 0.0
	if shutter_l != null:
		shutter_l.position = SHUTTER_L_ACTIVE if left_on else SHUTTER_L_RETRACTED
		_set_shutter_collision(shutter_l, left_on)
	if shutter_r != null:
		shutter_r.position = SHUTTER_R_ACTIVE if right_on else SHUTTER_R_RETRACTED
		_set_shutter_collision(shutter_r, right_on)
	if boss != null:
		boss.shutters_active_l = left_on
		boss.shutters_active_r = right_on


func _set_shutter_collision(shutter: WallSurface, enabled: bool) -> void:
	if shutter == null:
		return
	var col := shutter.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col != null:
		col.set_deferred("disabled", not enabled)


## 跟随底橙墙 scale.x 压缩弹出动画，同步驱动弹簧活塞与空气气浪圈
func _update_pistons() -> void:
	_drive_single_piston(orange_l, piston_l, 1.0, true)
	_drive_single_piston(orange_r, piston_r, -1.0, false)


func _drive_single_piston(wall: WallSurface, piston: Node3D, inward_sign: float, is_left: bool) -> void:
	if wall == null or piston == null:
		return
	var vis := wall.get_node_or_null("VisualRoot") as Node3D
	if vis == null:
		return
	var sx: float = vis.scale.x
	var shift: float = (sx - 1.0) * 1.15 * inward_sign
	piston.position.x = (-11.78 if is_left else 11.78) + shift
	if sx < 0.85:
		if is_left and _piston_l_armed:
			_piston_l_armed = false
			_spawn_air_puff(Vector3(-10.15, 0.95, 0.25), Vector3.RIGHT)
		elif not is_left and _piston_r_armed:
			_piston_r_armed = false
			_spawn_air_puff(Vector3(10.15, 0.95, 0.25), Vector3.LEFT)
	elif sx > 0.96:
		if is_left:
			_piston_l_armed = true
		else:
			_piston_r_armed = true


func _spawn_air_puff(pos: Vector3, _dir: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.52
	torus.outer_radius = 0.68
	ring.mesh = torus
	ring.rotation = Vector3(0.0, PI * 0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.94, 0.72, 0.88)
	ring.set_surface_override_material(0, mat)
	add_child(ring)
	ring.global_position = pos
	ring.scale = Vector3(0.45, 0.45, 0.45)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(1.8, 1.8, 1.8), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tw.chain().tween_callback(ring.queue_free)


func _on_wake_trigger_entered(body: Node3D) -> void:
	if body.is_in_group(&"player") and not boss.permanently_defeated and boss.state == BossRollerBeetle.BossState.DORMANT:
		boss.wake_up(boss.retry_fast_mode)
		_refresh_boss_hud()


func _on_escape_trigger_entered(body: Node3D) -> void:
	if not body.is_in_group(&"player"):
		return
	_check_escape_by_center()


## 以玩家中心点校验右缘 x <= -11.80（避免 0.34m 胶囊贴墙站在 x=-11.5 时误触发脱战重置！）
func _check_escape_by_center() -> void:
	if player == null or boss == null or boss.permanently_defeated or boss.is_defeated:
		return
	if boss.state == BossRollerBeetle.BossState.DORMANT:
		return
	if player.global_position.x <= -11.80 and player.global_position.y >= 2.65:
		_reset_arena_on_escape()


func _reset_arena_on_escape() -> void:
	_clear_projectiles()
	set_shutters_active(false, 0.0)
	SaveBell.reset_respawnable_enemies(get_tree())
	if energy_orb != null:
		energy_orb.reset_orb()
	_refresh_boss_hud()
	_show_toast("已退回左前厅脱战，铆钉滚筒兽恢复 44/44 HP（D-32）", Color(0.76, 0.90, 0.96))


func _on_save_bell_activated(_bell_node: SaveBell, spawn_pos: Vector3) -> void:
	player.on_saved_at(spawn_pos)
	_clear_projectiles()
	set_shutters_active(false, 0.0)
	SaveBell.reset_respawnable_enemies(get_tree())
	if energy_orb != null:
		energy_orb.reset_orb()
	_refresh_boss_hud()
	if boss.permanently_defeated:
		_show_toast("存档钟已敲响！已击败的铆钉滚筒兽不会复活", Color(1.0, 0.88, 0.42))
	else:
		_show_toast("存档钟已敲响！回满血、重置 Boss 至 44/44 HP", Color(1.0, 0.86, 0.36))


func _on_shutters_requested(active: bool, duration: float) -> void:
	set_shutters_active(active, duration)


func _on_shutter_slammed_open(side: int) -> void:
	if side < 0:
		shutters_l_active = false
		boss.shutters_active_l = false
		_set_shutter_collision(shutter_l, false)
		_spawn_air_puff(Vector3(-9.9, 1.3, 0.3), Vector3.RIGHT)
	else:
		shutters_r_active = false
		boss.shutters_active_r = false
		_set_shutter_collision(shutter_r, false)
		_spawn_air_puff(Vector3(9.9, 1.3, 0.3), Vector3.LEFT)


func _on_boss_outro_started() -> void:
	_clear_projectiles()
	set_shutters_active(false, 0.0)
	_refresh_boss_hud()


func _on_victory_ramp_ready() -> void:
	open_exit_and_ramp()


## 同步开启右阳台闸门与启用铁铲永久跳坡（亦供冒烟测试校验）
func open_exit_and_ramp() -> void:
	right_gate_open = true
	if right_exit_gate != null:
		var gcol := right_exit_gate.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if gcol != null:
			gcol.set_deferred("disabled", true)
		var tw := create_tween()
		tw.tween_property(right_exit_gate, "position:y", GATE_OPEN_Y, 0.95).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if plow_ramp_body != null:
		plow_ramp_body.visible = true
		var rcol := plow_ramp_body.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if rcol != null:
			rcol.set_deferred("disabled", false)


func _apply_gate_and_ramp_immediate(open: bool) -> void:
	right_gate_open = open
	if right_exit_gate != null:
		right_exit_gate.position.y = GATE_OPEN_Y if open else GATE_CLOSED_Y
		var gcol := right_exit_gate.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if gcol != null:
			gcol.set_deferred("disabled", open)
	if plow_ramp_body != null:
		plow_ramp_body.visible = open
		var rcol := plow_ramp_body.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if rcol != null:
			rcol.set_deferred("disabled", not open)


## 按 R / 点击「重打」按钮：干净秒重打整场 Boss 战！
func full_retry_reset() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	_clear_projectiles()
	_apply_shutter_state_immediate(false, false)
	_apply_gate_and_ramp_immediate(false)
	if energy_orb != null:
		energy_orb.reset_orb()
	boss.force_retry_reset()
	player.reset_for_playground(Vector3(-8.4, 0.85, 0.0))
	player.respawn_position = Vector3(-16.8, 3.82, 0.0)
	boss.wake_up(true)
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重打！铆钉滚筒兽 44/44 HP 秒开！", Color(0.98, 0.84, 0.40))


func _on_reward_collected(_star_id: String) -> void:
	_star_collected = true
	if audio_chime != null:
		audio_chime.play_star_pickup()
	_show_toast("取得试航勋章金星！感谢体验 #1 Boss「铆钉滚筒兽」", Color(1.0, 0.90, 0.32))


func _clear_projectiles() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		node.queue_free()


func _update_camera(delta: float) -> void:
	var desired := CAM_FIGHT_POS
	if player != null:
		if player.global_position.x < -11.6:
			desired = CAM_FOYER_POS
		elif player.global_position.x > 11.2:
			desired = CAM_BALCONY_POS
	camera.position = camera.position.lerp(desired, minf(1.0, delta * 5.0))

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _setup_dust_motes() -> void:
	if dust_root == null:
		return
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.045
	mote_mesh.height = 0.09
	var mote_mat := StandardMaterial3D.new()
	mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_mat.albedo_color = Color(1.0, 0.90, 0.62, 0.55)
	for i in range(18):
		var m := MeshInstance3D.new()
		m.mesh = mote_mesh
		m.set_surface_override_material(0, mote_mat)
		var base_pos := Vector3(randf_range(-8.5, 8.5), randf_range(1.2, 7.6), randf_range(-2.2, 0.6))
		m.position = base_pos
		dust_root.add_child(m)
		_dust_seeds.append({
			"node": m,
			"base": base_pos,
			"phase": randf() * TAU,
			"speed": randf_range(0.4, 0.95),
		})


func _update_atmosphere(delta: float) -> void:
	if bg_ring_a != null:
		bg_ring_a.rotation.z += delta * 0.06
	if bg_ring_b != null:
		bg_ring_b.rotation.z -= delta * 0.045
	var t: float = Time.get_ticks_msec() * 0.001
	for d in _dust_seeds:
		var m := d["node"] as Node3D
		var bp: Vector3 = d["base"]
		var ph: float = float(d["phase"])
		var sp: float = float(d["speed"])
		m.position = bp + Vector3(sin(t * sp + ph) * 0.35, cos(t * sp * 0.7 + ph) * 0.28, 0.0)


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or player.has_swallowed_projectile:
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_active = false
	if not player.has_swallowed_projectile:
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	var tw := create_tween()
	flash_overlay.color = Color(0.98, 0.92, 0.80, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.78, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_lid_changed(_lid: int, _max_lid: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(_new_phase: int) -> void:
	_refresh_boss_hud()


func _init_hud_styles() -> void:
	_energy_border_normal = StyleBoxFlat.new()
	_energy_border_normal.bg_color = Color(0.06, 0.10, 0.16, 0.90)
	_energy_border_normal.border_width_left = 2
	_energy_border_normal.border_width_top = 2
	_energy_border_normal.border_width_right = 2
	_energy_border_normal.border_width_bottom = 2
	_energy_border_normal.border_color = Color(0.32, 0.62, 0.72, 0.85)
	_energy_border_normal.corner_radius_top_left = 4
	_energy_border_normal.corner_radius_top_right = 4
	_energy_border_normal.corner_radius_bottom_right = 4
	_energy_border_normal.corner_radius_bottom_left = 4

	_energy_border_exhausted = _energy_border_normal.duplicate() as StyleBoxFlat
	_energy_border_exhausted.border_color = Color(0.92, 0.34, 0.28, 0.95)
	_energy_border_exhausted.border_width_left = 3
	_energy_border_exhausted.border_width_top = 3
	_energy_border_exhausted.border_width_right = 3
	_energy_border_exhausted.border_width_bottom = 3


func _build_hp_pips() -> void:
	for child in hp_row.get_children():
		if child is ColorRect:
			child.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 13)
		pip.color = Color(0.92, 0.34, 0.26)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_player_hud() -> void:
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.92, 0.35, 0.26) if i < player.hp else Color(0.22, 0.25, 0.32, 0.7)
	energy_bar.max_value = maxf(1.0, player.max_normal_energy)
	energy_bar.value = player.normal_energy
	energy_label.text = "%d" % int(roundf(player.normal_energy))
	if player.energy_exhausted:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_exhausted)
		power_badge.text = "力竭：需静止回满 100%"
		power_badge.visible = true
	elif player.is_regenerating:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_normal)
		power_badge.text = "回能：静止恢复中"
		power_badge.visible = true
	else:
		energy_panel.add_theme_stylebox_override("panel", _energy_border_normal)
		power_badge.visible = false

	for child in overcharge_row.get_children():
		child.queue_free()
	var filled_float: float = player.overcharge_energy / 100.0
	for i in range(player.overcharge_max):
		var slot := ColorRect.new()
		slot.custom_minimum_size = Vector2(16, 16)
		slot.pivot_offset = Vector2(8, 8)
		slot.rotation = deg_to_rad(45.0)
		slot.color = Color(1.0, 0.84, 0.22, 1.0) if clampf(filled_float - float(i), 0.0, 1.0) >= 0.99 else Color(0.26, 0.30, 0.38, 0.75)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(22, 22)
		slot.position = Vector2(3, 3)
		holder.add_child(slot)
		overcharge_row.add_child(holder)
	overcharge_text.text = "%.1f / %d" % [filled_float, player.overcharge_max]
	state_label.text = "状态：" + player.get_state_label_text()


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	boss_hp_bar.max_value = boss.max_hp
	boss_hp_bar.value = boss.hp
	boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss.is_defeated:
		boss_phase_label.text = "✓ 试航合格"
		boss_phase_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.78))
	elif boss.phase == 2:
		boss_phase_label.text = "P2 · 朱红✗暴走"
		boss_phase_label.add_theme_color_override("font_color", Color(0.96, 0.38, 0.28))
	else:
		boss_phase_label.text = "P1 · 黄旗测航"
		boss_phase_label.add_theme_color_override("font_color", Color(0.96, 0.86, 0.44))

	if boss.lid_hp >= 2:
		boss_lid_label.text = "背盖：■■ 铜箍完好（铁球/反吐破甲）"
		boss_lid_label.add_theme_color_override("font_color", Color(0.95, 0.78, 0.38))
	elif boss.lid_hp == 1:
		boss_lid_label.text = "背盖：■□ 裂瓷暴露（再砸 1 次掀翻！）"
		boss_lid_label.add_theme_color_override("font_color", Color(0.98, 0.62, 0.32))
	else:
		boss_lid_label.text = "背盖：□□ 软肚皮暴露！"
		boss_lid_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.34))


func _show_toast(message: String, color: Color) -> void:
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 2.8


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
	for n in get_tree().get_nodes_in_group(&"cjk_label3d"):
		if n is Label3D:
			(n as Label3D).font = sys_font


func _apply_font_recursive(node: Node, font: Font) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", font)
	elif node is Button:
		(node as Button).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
