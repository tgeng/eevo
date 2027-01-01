extends SceneTree

## 05 · 砸锤监工 Boss（F11 · 破坏 vs 修理双结局重制版）Headless 冒烟测试
## 运行方式：
## /opt/homebrew/bin/godot --headless --path /Users/tgeng/dev/eevo/game --script res://tests/smoke_test_boss_domino.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("BOSS 05 SABOTAGE SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _clear_inputs() -> void:
	for a in [&"move_left", &"move_right", &"move_up", &"move_down", &"jump_glide", &"iron_ball", &"bell_tuck", &"dash_jet", &"chime", &"attack", &"ultimate", &"tether_magnet"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_domino.tscn") as PackedScene
	_assert(packed != null, "proto_boss_domino.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	for _i in range(4):
		await physics_frame

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossDomino") as BossDomino
	_assert(player != null and boss != null, "Core player/boss nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossDomino must NOT extend TestEnemy")
	_assert(scene.get_node_or_null("Arena/EscapeZone") == null, "D-77: mid-fight EscapeZone MUST be removed")

	# 1. Exact initial inventory (12 slots: 8 standing + 4 open, 10 rack spares = 18 live beams, 7 bulbs, HP 220)
	_assert(boss.max_hp == 220 and BossDomino.PHASE_2_THRESHOLD == 110, "Boss HP must be 220 (110+110)")
	_assert(int(scene.get("live_beams")) == 18, "Initial live_beams must be 18")
	_assert(int(scene.get("bulbs_left")) == 7, "Initial 断料槽 bulbs_left must be 7")
	_assert(int(scene.call("get_standing_count")) == 8, "Initial standing beams must be 8")
	_assert(int(scene.get("rack_spare_count")) == 10, "Initial rack spares must be 10")
	_assert(int(scene.call("get_conservation_total")) == 18, "Conservation total must equal 18")

	# 2. Sturdier beam state machine (8 -> 6 -> 4 unsleeved -> 2 -> CRACKED) + zero bulb drift
	boss.state = BossDomino.BossState.DORMANT
	var r1: String = String(scene.call("damage_standing_beam", 0, &"whip"))
	_assert(r1 == "damaged" and int(scene.call("get_slot_hp", 0)) == 6, "X/J #1 must chip sturdy locked beam (8->6)")
	_assert(int(scene.get("bulbs_left")) == 7, "Damaging standing beam must NOT dim bulb")
	_assert(String(scene.call("damage_standing_beam", 0, &"whip")) == "cooldown", "0.25s per-beam cooldown must reject immediate repeat hit")
	for _f in range(20):
		await physics_frame
	var r2: String = String(scene.call("damage_standing_beam", 0, &"whip"))
	_assert(r2 == "unsleeved" and int(scene.call("get_slot_hp", 0)) == 4, "X/J #2 must unsleeve sturdy beam (6->4)")
	for _f in range(20):
		await physics_frame
	var r3: String = String(scene.call("damage_standing_beam", 0, &"whip"))
	_assert(r3 == "damaged" and int(scene.call("get_slot_hp", 0)) == 2, "X/J #3 must chip unsleeved beam (4->2)")
	for _f in range(20):
		await physics_frame
	var r4: String = String(scene.call("damage_standing_beam", 0, &"whip"))
	_assert(r4 == "cracked" and int(scene.call("get_cracked_floor_count")) == 1, "X/J #4 must drop sturdy beam to CRACKED floor debris")
	_assert(int(scene.get("live_beams")) == 18 and int(scene.get("bulbs_left")) == 7, "CRACKED floor beam MUST remain in live_beams and NOT dim bulb!")
	_assert(int(scene.call("get_conservation_total")) == 18, "Conservation total must stay 18 when cracked")
	var sh_ok: bool = bool(scene.call("shatter_cracked_beam", 0, &"whip"))
	_assert(sh_ok and int(scene.get("live_beams")) == 17 and int(scene.get("bulbs_left")) == 6, "SHATTERED must decrement live_beams to 17 and dim 1 bulb (7->6)")
	_assert(int(scene.call("get_conservation_total")) == 18, "Conservation total must stay 18 after shatter")

	# 3. LT/Q ultimate deals 6 HP + 1.2s stun and CANNOT pop beam sleeves or pull release bolt
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.state = BossDomino.BossState.DORMANT
	var hp_pre_ult: int = boss.hp
	boss.take_damage(3, Vector3.RIGHT, true, true, &"ultimate_shockwave")
	boss.apply_stun(2.5, Vector3.RIGHT) # Simulate EevoPlayer._apply_radial_blast unconditional 2.5s call
	_assert(hp_pre_ult - boss.hp == 6, "LT/Q ultimate must deal 6 HP to Boss (got %d)" % (hp_pre_ult - boss.hp))
	_assert(boss.stun_timer <= 1.21 and boss.stun_timer >= 1.15, "LT/Q ultimate stun MUST be capped at 1.2s (got %.2f)" % boss.stun_timer)
	_assert(String(scene.call("damage_standing_beam", 1, &"ultimate_shockwave")) == "immune", "LT/Q must NOT unsleeve locked beam")
	_assert(not bool(scene.call("pull_rack_release_bolt", &"ultimate_shockwave")), "LT/Q must NOT snap rack release bolt")

	# 4. Critic R2 Patch #1: B+RB single iron-jet dash pass caps at MAX 1 sleeve pop!
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.state = BossDomino.BossState.DORMANT
	player.current_state = EevoPlayer.MoveState.IRON_JET
	player.global_position = Vector3(-8.25, 0.85, 0.0) # slot 0
	scene.call("_tick_player_beam_interactions")
	player.global_position = Vector3(-6.75, 0.85, 0.0) # slot 1
	scene.call("_tick_player_beam_interactions")
	player.global_position = Vector3(-5.25, 0.85, 0.0) # slot 2
	scene.call("_tick_player_beam_interactions")
	var unsleeved_after_pass: int = 0
	for si in [0, 1, 2]:
		if int(scene.call("get_slot_state", si)) == 2:
			unsleeved_after_pass += 1
	_assert(unsleeved_after_pass == 1, "Single B+RB dash pass MUST pop at most 1 sleeve (got %d)" % unsleeved_after_pass)
	player.current_state = EevoPlayer.MoveState.NORMAL
	scene.call("_tick_player_beam_interactions") # Exited dash → reset cap
	player.current_state = EevoPlayer.MoveState.IRON_JET
	player.global_position = Vector3(-6.75, 0.85, 0.0) # slot 1 on fresh pass
	scene.call("_tick_player_beam_interactions")
	_assert(int(scene.call("get_slot_state", 1)) == 2, "Second B+RB dash pass must be able to pop 1 more sleeve")

	# 5. Critic R2 Patch #2A: Release bolt drops EXACTLY 1 CRACKED beam, max 2 pulls (P1 #1, P2 #2), triggers RALLY_WHISTLE!
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.state = BossDomino.BossState.DORMANT
	var minions_before: int = int(scene.call("get_minion_count"))
	var pull1: bool = bool(scene.call("pull_rack_release_bolt", &"whip"))
	_assert(pull1 and int(scene.get("bolt_pulls_used")) == 1, "P1 release bolt pull #1 must succeed")
	_assert(int(scene.call("get_cracked_floor_count")) == 1, "Release bolt MUST drop EXACTLY 1 CRACKED beam (got %d)" % int(scene.call("get_cracked_floor_count")))
	_assert(int(scene.get("bulbs_left")) == 7, "Dropped spare CRACKED beam must NOT dim bulb yet")
	_assert(boss.rally_whistle_count == 1 and boss.state == BossDomino.BossState.RALLY_WHISTLE, "Release bolt MUST trigger RALLY_WHISTLE")
	_assert(int(scene.call("get_minion_count")) == minions_before + 2, "RALLY_WHISTLE must summon 2 fresh repair minions")
	_assert(not bool(scene.call("pull_rack_release_bolt", &"whip")), "Release bolt #2 MUST stay locked in P1")
	boss.enter_phase_2()
	var pull2: bool = bool(scene.call("pull_rack_release_bolt", &"whip"))
	_assert(pull2 and int(scene.get("bolt_pulls_used")) == 2, "P2 must unlock release bolt pull #2")
	_assert(not bool(scene.call("pull_rack_release_bolt", &"whip")), "Release bolt must hard-cap at max 2 pulls total")

	# 6. MAG_CLAMP D-83 red-laser lock + B+LB deflect (6/8 HP + 1.3/1.6s stun + fixed 1 beam snapped)
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	var standing_pre_deflect: int = int(scene.call("get_standing_count"))
	var hp_pre_mag1: int = boss.hp
	boss.start_mag_clamp(false)
	_assert(boss.get_attack_weight() == &"heavy" and boss.is_telegraphing, "MAG_CLAMP must have heavy attack weight and telegraph")
	boss.on_heavy_parried(Vector3(0.0, 0.85, 0.0), Vector3.UP)
	_assert(hp_pre_mag1 - boss.hp == 6, "P1 MAG_CLAMP B+LB deflect must deal 6 HP (got %d)" % (hp_pre_mag1 - boss.hp))
	_assert(absf(boss.stun_timer - 1.3) <= 0.05 and boss.hat_pop_count >= 1, "P1 MAG_CLAMP deflect must stun 1.3s and pop cap (stun=%.2f)" % boss.stun_timer)
	_assert(standing_pre_deflect - int(scene.call("get_standing_count")) == 1, "MAG_CLAMP deflect MUST snap FIXED 1 standing beam (delta=%d)" % (standing_pre_deflect - int(scene.call("get_standing_count"))))
	_assert(int(scene.get("bulbs_left")) == 7, "Snapped beam becomes CRACKED (does NOT dim bulb until shattered)")

	# Phase 2 MAG_CLAMP deflect -> 8 HP + 1.6s stun
	boss.enter_phase_2()
	boss.state = BossDomino.BossState.PATROL
	var hp_pre_mag2: int = boss.hp
	boss.start_mag_clamp(false)
	boss.on_heavy_parried(Vector3(0.0, 0.85, 0.0), Vector3.UP)
	_assert(hp_pre_mag2 - boss.hp == 8, "P2 MAG_CLAMP B+LB deflect must deal 8 HP (got %d)" % (hp_pre_mag2 - boss.hp))
	_assert(absf(boss.stun_timer - 1.6) <= 0.05, "P2 MAG_CLAMP deflect must stun 1.6s (got %.2f)" % boss.stun_timer)

	# 7. D-87 boundaries: STEAM_DROP unparryable; SHEAR_BOLT_VOLLEY captured ONLY by single-tap LB, NOT B+LB
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.start_steam_drop()
	var wave: BossGroundWave = null
	for _f in range(55):
		await physics_frame
		for p in get_nodes_in_group(&"enemy_projectiles"):
			if p is BossGroundWave:
				wave = p as BossGroundWave
				break
		if wave != null:
			break
	_assert(wave != null and not wave.can_parry and not wave.can_swallow, "STEAM_DROP ground wave MUST be unparryable & unswallowable (D-87)")

	boss.start_shear_bolt_volley()
	var rivet: EnemyProjectile = null
	for _f in range(60):
		await physics_frame
		for p in get_nodes_in_group(&"enemy_projectiles"):
			if p is EnemyProjectile and bool(p.get_meta("is_hot_rivet", false)):
				rivet = p as EnemyProjectile
				break
		if rivet != null:
			break
	_assert(rivet != null and rivet.can_parry and rivet.can_swallow, "SHEAR_BOLT_VOLLEY rivet must be parryable & swallowable")
	# B+LB heavy parry must block/shatter WITHOUT entering D-60 time-stop!
	player.call("_open_parry_window", &"heavy")
	var heavy_res: String = player.receive_projectile(rivet)
	_assert(heavy_res == "blocked" and not player.has_swallowed_projectile, "B+LB MUST NOT capture rivet into D-60 swallow!")
	# Single-tap LB light parry captures into D-60!
	player.call("_open_parry_window", &"light")
	var light_res: String = player.receive_projectile(rivet)
	_assert(light_res == "parried" and player.has_swallowed_projectile, "Single-tap LB MUST capture rivet into D-60 swallow!")
	player.call("_clear_swallow_state")
	Engine.time_scale = 1.0
	var hp_pre_spit: int = boss.hp
	boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(hp_pre_spit - boss.hp == 4, "D-60 swallow_shot must apply 2x Boss multiplier (4 HP)")

	# 8. 2.7s bell alarm cancel pops CRACKED (NOT -1 bulb) + 1.3s stun; 3 topples lose condition
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.state = BossDomino.BossState.DORMANT
	for slot_i in [3, 6, 9, 11]:
		scene.call("fill_slot_from_spare", slot_i, "auto")
	_assert(bool(scene.get("bell_alarm_active")) and is_equal_approx(float(scene.get("bell_alarm_timer")), 2.7), "Filling 12th slot must trigger 2.7s bell alarm")
	var bulbs_pre_cancel: int = int(scene.get("bulbs_left"))
	var canceled: bool = bool(scene.call("cancel_bell_alarm", &"whip_bell"))
	_assert(canceled and not bool(scene.get("bell_alarm_active")), "Alarm cancel must stop alarm")
	_assert(int(scene.get("bulbs_left")) == bulbs_pre_cancel, "Alarm cancel MUST pop beam CRACKED without losing a bulb!")
	_assert(int(scene.call("get_cracked_floor_count")) == 1, "Alarm cancel must leave 1 CRACKED floor beam")
	_assert(boss.stun_timer >= 1.25, "Alarm cancel must stun Boss 1.3s")

	# 3 topples lose condition
	scene.call("_resolve_hammer_topple")
	scene.call("_resolve_hammer_topple")
	scene.call("_resolve_hammer_topple")
	_assert(int(scene.get("topples_completed")) == 3 and String(scene.get("ending_type")) == "lose", "3 completed topples must trigger lose condition")

	# 8b. Domino cascade animation + wide-area resonance immobilization (special resonant material!)
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.state = BossDomino.BossState.DORMANT
	player.global_position = Vector3(-4.0, 0.85, 0.0)
	player.velocity = Vector3.ZERO
	var start_x_before_topple: float = player.global_position.x
	for slot_i in [3, 6, 9, 11]:
		scene.call("fill_slot_from_spare", slot_i, "auto")
	scene.call("_resolve_hammer_topple")
	_assert(bool(scene.get("cascade_active")), "Topple MUST start visible domino cascade animation")
	_assert(int(scene.get("last_cascade_fallen_count")) == 12, "Full bridge topple must cascade all 12 dominoes")
	_assert(player.is_resonance_stunned() and int(scene.get("resonance_stun_triggers")) == 1, "Topple resonance wave MUST immobilize player inside bridge radius")
	Input.action_press(&"move_right")
	for _f in range(15):
		await physics_frame
	Input.action_release(&"move_right")
	_assert(absf(player.global_position.x - start_x_before_topple) <= 0.15, "Player MUST be unable to walk while resonance-stunned (dx=%.2f)" % absf(player.global_position.x - start_x_before_topple))
	var fallen_angle_11: float = float(scene.call("get_slot_pivot_angle", 11))
	_assert(fallen_angle_11 > 0.8, "Domino #11 must visibly tip over from bottom pivot (got %.2f rad)" % fallen_angle_11)
	# Wait for cascade to finish falling → dominoes MUST stay FALLEN (NOT magically stand back up!)
	for _f in range(120):
		await physics_frame
	_assert(not bool(scene.get("cascade_active")), "Cascade must complete and enter FALLEN state")
	_assert(int(scene.call("get_fallen_count")) >= 8, "Fallen dominoes MUST remain fallen waiting for minions to lift (got %d)" % int(scene.call("get_fallen_count")))
	_assert(int(scene.call("get_conservation_total")) == 18, "Conservation total must remain 18 after domino cascade")
	_assert(float(scene.call("get_slot_pivot_angle", 0)) > 0.1, "Domino #0 MUST still be tilted/lying down before minion finishes lifting it (got %.2f rad)" % float(scene.call("get_slot_pivot_angle", 0)))
	_assert(not player.is_resonance_stunned(), "Player resonance stun must expire cleanly after duration")

	# 8c. Fragile minions (1-hit X/J defeat) & infinite respawn
	var m_before_kill: int = int(scene.call("get_minion_count"))
	_assert(m_before_kill >= 1, "Must have at least 1 active minion")
	var killed: int = int(scene.call("damage_minion_near", 0.0, 20.0, 2))
	_assert(killed == m_before_kill and int(scene.call("get_minion_count")) == 0, "1-hit 2 dmg must defeat fragile minions")
	_assert(int(scene.get("minions_defeated_count")) == m_before_kill, "minions_defeated_count must track defeated minions")
	for _f in range(175):
		await physics_frame
	_assert(int(scene.call("get_minion_count")) >= 1, "Defeated minions MUST infinitely respawn from vents")

	# 8d. Intact dropped spare beam: player can crack it, OR new minion picks it up intact!
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.state = BossDomino.BossState.DORMANT
	scene.call("_spawn_dropped_intact_beam", -3.0)
	scene.set("rack_spare_count", int(scene.get("rack_spare_count")) - 1)
	_assert(int(scene.call("get_dropped_intact_count")) == 1 and int(scene.call("get_cracked_floor_count")) == 0, "Dropped spare beam must spawn INTACT (not cracked)")
	_assert(int(scene.call("get_conservation_total")) == 18, "Conservation total must stay 18 with intact dropped beam")
	var cracked_hits: int = int(scene.call("damage_dropped_intact_near", -3.0, 1.5, &"whip"))
	_assert(cracked_hits == 1 and int(scene.call("get_dropped_intact_count")) == 0 and int(scene.call("get_cracked_floor_count")) == 1, "Player hitting intact dropped beam must crack it into CRACKED")
	_assert(int(scene.call("get_conservation_total")) == 18, "Conservation total must stay 18 after cracking dropped beam")

	# 8e. Damaged standing domino gets repaired back to full 8 HP STANDING_LOCKED by minion;
	#     fallen/dropped/cracked beams match exact standing domino dimensions (2.55 x 0.56 x 0.72)
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.state = BossDomino.BossState.DORMANT
	scene.call("damage_standing_beam", 0, &"iron_jet") # 8 -> 4 unsleeved
	_assert(int(scene.call("get_slot_hp", 0)) == 4 and int(scene.call("get_slot_state", 0)) == 2, "Slot 0 must be unsleeved at 4 HP before repair")
	for _f in range(180):
		await physics_frame
	_assert(int(scene.call("get_slot_hp", 0)) == 8 and int(scene.call("get_slot_state", 0)) == 1, "Minion must repair damaged domino back to full 8 HP STANDING_LOCKED (got hp=%d state=%d)" % [int(scene.call("get_slot_hp", 0)), int(scene.call("get_slot_state", 0))])
	_assert(is_equal_approx(float(scene.get("DOMINO_HEIGHT")), 2.55) and is_equal_approx(float(scene.get("DOMINO_WIDTH")), 0.56) and is_equal_approx(float(scene.get("DOMINO_DEPTH")), 0.72), "Domino dimensions must stay unified at 2.55 x 0.56 x 0.72")

	# 9. Environment hooks: 0.0g hydraulic piston rail & vacuum bone-conduction bell
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	scene.call("set_chamber_gravity", 0.0)
	_assert(bool(scene.call("is_hammer_on_rail")) and is_equal_approx(player.gravity_strength, 0.0), "0.0g must enable hydraulic piston rail mode")
	scene.call("set_vacuum_mode", true)
	_assert(player.in_vacuum, "set_vacuum_mode(true) must propagate to player.in_vacuum")
	scene.call("_spawn_cracked_floor_beam", player.global_position.x, true)
	player.global_position.y = 4.5 # Airborne in vacuum
	player.velocity = Vector3.ZERO
	await physics_frame
	var air_chime: bool = bool(scene.call("ring_chime_at_player"))
	_assert(not air_chime and int(scene.call("get_cracked_floor_count")) == 1, "Vacuum bell ring while airborne MUST NOT bone-conduct shatter beam")
	player.global_position.y = 0.65
	player.velocity = Vector3(0.0, -4.0, 0.0)
	for _f in range(6):
		await physics_frame
	var gnd_chime: bool = bool(scene.call("ring_chime_at_player"))
	_assert(gnd_chime and int(scene.call("get_cracked_floor_count")) == 0, "Vacuum bell ring while grounded on steel bridge MUST shatter nearby CRACKED beam")

	# 10. Dual Ending #1: COMBAT_SLAY (hp <= 0 && live_beams > 11) -> salvage steel collectible
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	var salvage_events: Array[Dictionary] = []
	scene.connect("salvage_steel_collected", func(amt: int, tot: int): salvage_events.append({"amt": amt, "tot": tot}))
	boss.hp = 10
	boss.take_damage(10, Vector3.LEFT, false, true, &"test_kill")
	await physics_frame
	_assert(String(scene.get("ending_type")) == "combat_slay", "Killing Boss with live_beams > 11 must resolve COMBAT_SLAY")
	_assert(boss.is_defeated and not boss.npc_mode, "COMBAT_SLAY must collapse Boss, not npc_mode")
	var avail: int = int(scene.get("salvage_steel_available"))
	_assert(avail == int(scene.get("live_beams")) and avail > 11, "COMBAT_SLAY salvage steel must equal remaining live_beams (got %d)" % avail)
	var collected: int = int(scene.call("collect_remaining_salvage_steel"))
	_assert(collected == avail and int(scene.get("collected_salvage_steel")) == avail, "Collecting salvage steel must record exact total")
	_assert(not salvage_events.is_empty() and int(salvage_events.back()["tot"]) == avail, "salvage_steel_collected signal must emit exact total")

	# 11. Dual Ending #2: SABOTAGE_SPARE (live_beams <= 11, INCLUDING SAME-TICK DUAL-KO TIEBREAKER!)
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	var npc_events: Array[Dictionary] = []
	scene.connect("npc_interacted", func(id: String, line: String): npc_events.append({"id": id, "line": line}))
	# Shatter 6 beams first (live_beams = 12, bulbs = 1), then same-tick drop hp->0 AND shatter 7th beam!
	for k in range(6):
		scene.call("_spawn_cracked_floor_beam", 0.0, true)
		scene.call("shatter_cracked_beam", 0, &"test_sabotage")
	_assert(int(scene.get("live_beams")) == 12 and int(scene.get("bulbs_left")) == 1, "After 6 shatters must have 12 live beams & 1 bulb")
	# Same tick: hp -> 0 AND shatter 7th beam -> MUST resolve as SABOTAGE_SPARE!
	boss.hp = 1
	boss.take_damage(1, Vector3.LEFT, false, true, &"test_dual_ko")
	scene.call("_spawn_cracked_floor_beam", 0.0, true)
	scene.call("shatter_cracked_beam", 0, &"test_dual_ko_beam")
	await physics_frame
	_assert(String(scene.get("ending_type")) == "sabotage_spare", "Same-tick dual-KO MUST resolve as SABOTAGE_SPARE (got %s)" % String(scene.get("ending_type")))
	_assert(boss.npc_mode and boss.state == BossDomino.BossState.NPC_IDLE and not boss.is_defeated and boss.hp >= 1, "SABOTAGE_SPARE Boss must survive in friendly NPC_IDLE with npc_mode == true")
	_assert(not boss.is_in_group(&"enemies") and boss.is_in_group(&"npcs"), "NPC Boss must be harmless (removed from enemies, added to npcs)")
	var talked: bool = bool(scene.call("interact_with_boss_npc"))
	_assert(talked and not npc_events.is_empty() and String(npc_events[0]["id"]) == "foreman_overseer", "Interacting with Boss NPC must emit npc_interacted")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must be 1.0")

	scene.queue_free()
	await process_frame
	if _failures.is_empty():
		print("BOSS 05 SABOTAGE SMOKE PASS: 18 beams / 7 bulbs / B+RB cap=1 / bolt=1 CRACKED max 2 + rally / MAG_CLAMP 6-8+1.3-1.6+1 beam / D-87 / 2.7s alarm / 3 topples / 0g rail / vacuum bell / dual endings + dual-KO tiebreaker")
		quit(0)
	else:
		print("BOSS 05 SABOTAGE SMOKE FAILED (%d): %s" % [_failures.size(), str(_failures)])
		quit(1)
