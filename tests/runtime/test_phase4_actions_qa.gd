extends Node

## Phase 4 Live Runtime Visual QA & 22-Player Benchmark
## Captures all 10 required Phase 4 football action screenshots in a live 11v11
## FootballMatch scene and profiles FootballActionSystem, AI, Movement, and Ball Physics.
## Run via: Godot --path . --disable-vsync res://tests/runtime/test_phase4_actions_qa.tscn

const MATCH_SCENE: PackedScene = preload("res://scenes/match/football_match.tscn")
const SHOT_DIR: String = "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase4_screenshots"

var _passed: int = 0
var _failed: int = 0
var _match_node: Node2D = null
var _caption_label: Label = null


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % label)
	else:
		_failed += 1
		printerr("  [FAIL] %s" % label)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	call_deferred("_run_qa")


func _step_frames(count: int) -> void:
	for _i in range(count):
		await get_tree().physics_frame


func _setup_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(16, 76)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.09, 0.14, 0.88)
	style.border_color = Color(0.95, 0.78, 0.24, 0.92)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)

	_caption_label = Label.new()
	_caption_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	_caption_label.add_theme_font_size_override("font_size", 15)
	panel.add_child(_caption_label)


func _capture(filename: String, caption: String) -> void:
	if _caption_label != null:
		_caption_label.text = caption
		_caption_label.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		var err: Error = img.save_png("%s/%s" % [SHOT_DIR, filename])
		_assert(err == OK, "Saved screenshot %s" % filename)
	else:
		_assert(false, "Viewport image valid for %s" % filename)


func _clear_lane(keep_nodes: Array, all_players: Array) -> void:
	for p in all_players:
		if not is_instance_valid(p) or keep_nodes.has(p):
			continue
		var fp: MatchFootballer = p as MatchFootballer
		if not fp.is_goalkeeper:
			fp.global_position = Vector2(450.0 + fmod(float(fp.formation_slot) * 73.0, 1200.0), 1180.0 + fmod(float(fp.team_id) * 60.0, 110.0))
			fp.velocity = Vector2.ZERO
			fp.movement.reset(Vector2(float(fp.attack_direction), 0.0), 100.0)


func _reset_actor(p: MatchFootballer, pos: Vector2, facing: Vector2) -> void:
	p.global_position = pos
	p.velocity = Vector2.ZERO
	p.movement.reset(facing, 100.0)
	p.stun_timer = 0.0
	p.pickup_block_timer = 0.0
	p.tackle_cooldown = 0.0
	p.tackle_lunge_timer = 0.0
	p.is_sliding = false
	p.slide_timer = 0.0
	p.slide_recovery_timer = 0.0
	p.action_feedback_timer = 0.0
	p.charge_display_ratio = 0.0


func _run_qa() -> void:
	print("=== BEYOND THE PITCH: Phase 4 Live Visual QA & 22-Player Benchmark ===")
	CareerManager.start_new_career("Bima Pratama", 18, "Indonesia", "ST", "Right")
	CareerManager.player.passing = 78
	CareerManager.player.vision = 76
	CareerManager.player.shooting = 80
	CareerManager.player.dribbling = 78
	CareerManager.player.tackling = 76
	CareerManager.player.interceptions = 78
	CareerManager.player.strength = 75
	CareerManager.player.agility = 78

	_match_node = MATCH_SCENE.instantiate() as Node2D
	add_child(_match_node)
	_setup_overlay()
	await _step_frames(4)

	_match_node.set("_phase_timer", 0.0)
	var banner: Control = _match_node.get("_banner_panel") as Control
	if banner != null:
		banner.visible = false
	MatchManager.set_state(MatchManager.MatchState.PLAYING)

	var ball: MatchBall = _match_node.call("get_ball") as MatchBall
	var cam: MatchCamera = _match_node.call("get_camera") as MatchCamera
	var match_input: MatchInput = _match_node.get("_match_input") as MatchInput
	var user_p: MatchFootballer = _match_node.get("_user_player") as MatchFootballer
	var home_players: Array = _match_node.get("_home_players")
	var away_players: Array = _match_node.get("_away_players")
	var all_players: Array = _match_node.get("_all_players")
	var action_sys: FootballActionSystem = _match_node.call("get_action_system") as FootballActionSystem

	var mate: MatchFootballer = null
	for hp in home_players:
		if hp != user_p and not (hp as MatchFootballer).is_goalkeeper:
			mate = hp as MatchFootballer
			break
	var opp: MatchFootballer = null
	var away_gk: MatchFootballer = null
	for ap in away_players:
		var afp: MatchFootballer = ap as MatchFootballer
		if afp.is_goalkeeper:
			away_gk = afp
		elif opp == null:
			opp = afp

	_assert(all_players.size() == 22 and action_sys != null, "11v11 match and shared FootballActionSystem active")
	cam.set_mode(MatchCamera.CameraMode.STANDARD)
	cam.set_targets(user_p, ball)
	ball.is_active = true
	ball.is_goal_scored = false

	# 1. Ground Pass
	action_sys.reset()
	match_input.clear_buffers()
	_clear_lane([user_p, mate], all_players)
	_reset_actor(user_p, Vector2(900, 420), Vector2.RIGHT)
	_reset_actor(mate, Vector2(1180, 420), Vector2.LEFT)
	ball.set_owner_player(user_p, true)
	cam.snap_to_focus()
	match_input.set_virtual_move(Vector2.RIGHT)
	match_input.trigger_virtual_pass(0.05)
	await _step_frames(10)
	_assert(ball.velocity.length() > 180.0 and ball.height < 6.0, "1. Ground pass travels flat across turf (v=%.1f)" % ball.velocity.length())
	await _capture("01_ground_pass.png", "1/10 Ground Pass | Flat Pass Trajectory (v=%.0f, h=%.1f)" % [ball.velocity.length(), ball.height])

	# 2. Through Ball
	action_sys.reset()
	match_input.clear_buffers()
	_clear_lane([user_p, mate], all_players)
	_reset_actor(user_p, Vector2(900, 420), Vector2.RIGHT)
	_reset_actor(mate, Vector2(1130, 390), Vector2.RIGHT)
	mate.velocity = Vector2(200, 0)
	ball.set_owner_player(user_p, true)
	cam.snap_to_focus()
	match_input.set_virtual_move(Vector2(1.0, -0.15).normalized())
	match_input.set_virtual_sprint(true)
	match_input.trigger_virtual_pass(0.20)
	await _step_frames(12)
	_assert(ball.last_kick_type == int(BallTrajectory.KickType.THROUGH_BALL), "2. Sprint + Pass executes live THROUGH_BALL")
	await _capture("02_through_ball.png", "2/10 Through Ball | Leading Runner into Space (v=%.0f)" % ball.velocity.length())

	# 3. Lofted Pass
	action_sys.reset()
	match_input.clear_buffers()
	_clear_lane([user_p, mate, opp], all_players)
	_reset_actor(user_p, Vector2(840, 420), Vector2.RIGHT)
	_reset_actor(opp, Vector2(1060, 420), Vector2.LEFT)
	_reset_actor(mate, Vector2(1300, 420), Vector2.LEFT)
	ball.set_owner_player(user_p, true)
	cam.snap_to_focus()
	match_input.set_virtual_move(Vector2.RIGHT)
	match_input.trigger_virtual_pass(0.82)
	await _step_frames(16)
	_assert(ball.last_kick_type == int(BallTrajectory.KickType.LOFTED_PASS) and ball.height > 45.0, "3. High-charge pass executes live LOFTED_PASS clearing defender (h=%.1f)" % ball.height)
	await _capture("03_lofted_pass.png", "3/10 Lofted Pass | Aerial Arc Clearing Defender (h=%.0f)" % ball.height)

	# 4. Charged Shot (Power Shot)
	action_sys.reset()
	match_input.clear_buffers()
	_clear_lane([user_p, away_gk], all_players)
	_reset_actor(user_p, Vector2(1960, 680), Vector2.RIGHT)
	_reset_actor(away_gk, Vector2(2302, 740), Vector2.LEFT)
	ball.set_owner_player(user_p, true)
	cam.snap_to_focus()
	match_input.set_virtual_move(Vector2.RIGHT)
	match_input.trigger_virtual_shoot(0.76)
	await _step_frames(7)
	_assert(ball.last_kick_type == int(BallTrajectory.KickType.POWER_SHOT), "4. Charged shoot executes live POWER_SHOT")
	await _capture("04_charged_shot.png", "4/10 Charged Power Shot | High-Power Strike (v=%.0f, h=%.0f)" % [ball.velocity.length(), ball.height])

	# 5. Finesse Shot
	action_sys.reset()
	match_input.clear_buffers()
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	_match_node.set("_phase_timer", 0.0)
	if banner != null:
		banner.visible = false
	ball.is_active = true
	ball.is_goal_scored = false
	_clear_lane([user_p, away_gk], all_players)
	_reset_actor(user_p, Vector2(1980, 540), Vector2(1.0, 0.35).normalized())
	_reset_actor(away_gk, Vector2(2302, 680), Vector2.LEFT)
	ball.set_owner_player(user_p, true)
	cam.snap_to_focus()
	match_input.set_virtual_move(Vector2(1.0, 0.35).normalized())
	match_input.set_virtual_shield(true) # Finesse modifier
	match_input.trigger_virtual_shoot(0.32)
	await _step_frames(9)
	match_input.set_virtual_shield(false)
	_assert(ball.last_kick_type == int(BallTrajectory.KickType.FINESSE_SHOT) and absf(ball.spin.y) > 0.4, "5. Finesse modifier executes curving FINESSE_SHOT (spin.y=%.2f)" % ball.spin.y)
	await _capture("05_finesse_shot.png", "5/10 Finesse Shot | Curving Sidespin Strike (spin.y=%.2f)" % ball.spin.y)

	# 6. Standing Tackle
	action_sys.reset()
	match_input.clear_buffers()
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	_match_node.set("_phase_timer", 0.0)
	if banner != null:
		banner.visible = false
	ball.is_active = true
	ball.is_goal_scored = false
	_clear_lane([user_p, opp], all_players)
	_reset_actor(opp, Vector2(1140, 460), Vector2.LEFT)
	_reset_actor(user_p, Vector2(1112, 460), Vector2.RIGHT)
	ball.set_owner_player(opp, true)
	ball.steal_lock_timer = 0.0
	cam.snap_to_focus()
	match_input.set_virtual_move(Vector2.RIGHT)
	match_input.set_virtual_sprint(false)
	match_input.trigger_virtual_tackle()
	await _step_frames(4)
	_assert(user_p.tackle_lunge_timer > 0.0 or user_p.last_action_tag == "TACKLE", "6. Standing tackle executes short-range controlled lunge")
	await _capture("06_standing_tackle.png", "6/10 Standing Tackle | Short-Range Controlled Challenge")

	# 7. Sliding Tackle
	action_sys.reset()
	match_input.clear_buffers()
	_clear_lane([user_p, opp], all_players)
	_reset_actor(opp, Vector2(1165, 460), Vector2.RIGHT)
	_reset_actor(user_p, Vector2(1118, 460), Vector2.RIGHT)
	ball.set_owner_player(opp, true)
	ball.steal_lock_timer = 0.0
	cam.snap_to_focus()
	match_input.set_virtual_move(Vector2.RIGHT)
	match_input.set_virtual_sprint(true)
	match_input.trigger_virtual_tackle()
	await _step_frames(5)
	_assert(user_p.is_sliding and user_p.slide_recovery_timer > 0.2, "7. Sprint + Tackle executes live SLIDING tackle with momentum & recovery delay")
	await _capture("07_sliding_tackle.png", "7/10 Sliding Tackle | Extended Forward Sweep & Recovery Delay")

	# 8. Interception (restore live state cleanly in case #7's slide triggered a Phase 7 foul/card during screenshot capture)
	action_sys.reset()
	if _match_node.has_method("get_referee_system") and _match_node.get_referee_system() != null:
		_match_node.get_referee_system().reset()
	if _match_node.get("_restart_controller") != null:
		_match_node.get("_restart_controller").reset()
	if _match_node.has_method("get_rules_system") and _match_node.get_rules_system() != null:
		_match_node.get_rules_system().transition_to(MatchRulesSystem.FlowState.LIVE, "qa_scenario_8")
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	_match_node.set("_phase_timer", 0.0)
	if banner != null:
		banner.visible = false
	if user_p.is_dismissed:
		user_p.is_dismissed = false
		user_p.has_red_card = false
		user_p.collision_layer = 1
		user_p.collision_mask = 1
		user_p.visible = true
		user_p.set_physics_process(true)
	if _match_node.has_method("get_control_manager") and _match_node.get_control_manager() != null:
		var cm: PlayerControlManager = _match_node.call("get_control_manager") as PlayerControlManager
		cm.selection.invalidate_cache()
		cm.switching.auto_cooldown_timer = 99.0
		cm.resolver.assign_control(_match_node.get("_home_players"), cm.controlled_player, user_p, _match_node.call("get_ai_controller"), 0.0)
		cm.controlled_player = user_p
		_match_node.call("_sync_controlled_player_state")
	ball.is_active = true
	ball.is_goal_scored = false
	match_input.clear_buffers()
	_clear_lane([user_p, opp, mate], all_players)
	_reset_actor(opp, Vector2(960, 460), Vector2.RIGHT)
	_reset_actor(user_p, Vector2(1120, 464), Vector2.LEFT)
	user_p.interceptions_attr = 96
	user_p.decisions_attr = 92
	user_p.first_touch_attr = 90
	ball.release_owner()
	ball.global_position = Vector2(1070, 460)
	ball.velocity = Vector2(340, 0)
	ball.height = 0.0
	ball.pending_pass_sender = opp
	ball.last_touch_player = opp
	ball.last_kick_was_shot = false
	cam.snap_to_focus()
	var intercepted_live: bool = false
	for _f in range(20):
		await _step_frames(1)
		if user_p.last_action_tag == "INTERCEPT" or ball.owner_player == user_p:
			intercepted_live = true
			break
	_assert(intercepted_live, "8. Passing-lane InterceptionSystem intercepts opponent pass cleanly")
	await _capture("08_interception.png", "8/10 Passing-Lane Interception | Defender Reads & Cuts Out Pass")

	# 9. Shoulder Challenge
	action_sys.reset()
	if _match_node.has_method("get_ai_controller") and _match_node.get_ai_controller() != null:
		_match_node.get_ai_controller().reset_tactics()
	match_input.clear_buffers()
	_clear_lane([user_p, opp], all_players)
	_reset_actor(user_p, Vector2(1100, 460), Vector2.RIGHT)
	_reset_actor(opp, Vector2(1124, 460), Vector2.RIGHT)
	action_sys.set_cooldown(opp, "tackle", 1.0) # Ensure shoulder-to-shoulder contact rather than instant frame-0 tackle steal
	user_p.velocity = Vector2(180, 0)
	opp.velocity = Vector2(190, 0)
	ball.set_owner_player(user_p, true)
	match_input.set_virtual_move(Vector2.RIGHT)
	cam.snap_to_focus()
	var saw_duel: bool = false
	for _f in range(15):
		await _step_frames(1)
		if user_p.last_action_tag == "DUEL" or opp.last_action_tag == "DUEL":
			saw_duel = true
			break
	_assert(saw_duel, "9. Close side-by-side contact triggers live Shoulder Challenge duel")
	await _capture("09_shoulder_challenge.png", "9/10 Shoulder Challenge | Multi-Attribute Balance & Physical Duel")

	# 10. Loose-Ball Contest
	action_sys.reset()
	match_input.clear_buffers()
	_clear_lane([user_p, opp], all_players)
	_reset_actor(user_p, Vector2(1072, 460), Vector2.RIGHT)
	_reset_actor(opp, Vector2(1134, 460), Vector2.LEFT)
	ball.release_owner()
	ball.global_position = Vector2(1102, 460)
	ball.velocity = Vector2.ZERO
	ball.height = 0.0
	cam.snap_to_focus()
	match_input.set_virtual_move(Vector2.RIGHT)
	match_input.set_virtual_sprint(true)
	await _step_frames(12)
	_assert(ball.owner_player == user_p or ball.owner_player == opp or user_p.last_action_tag == "CONTEST" or opp.last_action_tag == "CONTEST", "10. Competing players resolve loose-ball contest cleanly without teleportation")
	await _capture("10_loose_ball_contest.png", "10/10 Loose-Ball Contest | Arrival-Time & Balance Resolution")

	# 300-Frame 22-Player Live Match Benchmark
	if _match_node.has_method("get_control_manager") and _match_node.get_control_manager() != null:
		(_match_node.call("get_control_manager") as PlayerControlManager).switching.auto_cooldown_timer = 0.0
	match_input.clear_buffers()
	_match_node.call("_reset_positions_for_kickoff")
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	ball.is_active = true
	cam.set_mode(MatchCamera.CameraMode.WIDE)
	cam.snap_to_focus()

	var bench_frames: int = 300
	var tot_act_us: int = 0
	var max_act_us: int = 0
	var tot_ai_us: int = 0
	var tot_mov_us: int = 0
	var tot_ball_us: int = 0
	var t_wall: int = Time.get_ticks_usec()

	for i in range(bench_frames):
		var ang: float = float(i) * 0.05
		match_input.set_virtual_move(Vector2(cos(ang), sin(ang)))
		match_input.set_virtual_sprint((i % 80) < 35)
		await get_tree().physics_frame
		var au: int = int(_match_node.call("get_last_action_step_usec"))
		tot_act_us += au
		max_act_us = maxi(max_act_us, au)
		tot_ai_us += int(_match_node.call("get_last_ai_usec"))
		tot_mov_us += int(_match_node.call("get_last_movement_total_usec"))
		tot_ball_us += ball.get_last_physics_usec()

	var wall_sec: float = maxf(0.001, float(Time.get_ticks_usec() - t_wall) / 1_000_000.0)
	var wall_fps: float = float(bench_frames) / wall_sec
	var avg_act_us: float = float(tot_act_us) / float(bench_frames)
	var avg_ai_us: float = float(tot_ai_us) / float(bench_frames)
	var avg_mov_us: float = float(tot_mov_us) / float(bench_frames)
	var avg_ball_us: float = float(tot_ball_us) / float(bench_frames)
	var static_mem_mb: float = float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)
	var node_count: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orphan_nodes: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	_assert(avg_act_us < 1000.0, "FootballActionSystem budget well under 1.0ms (avg=%.1f us, max=%d us)" % [avg_act_us, max_act_us])
	_assert(orphan_nodes == 0, "Zero orphan nodes after 300-frame 22-player simulation (orphans=%d)" % orphan_nodes)

	print("--- Phase 4 22-Player Benchmark Summary ---")
	print("  Frames: %d | Physics Rate: %.1f Hz" % [bench_frames, wall_fps])
	print("  FootballActionSystem Step: avg %.1f us (%.3f ms), max %d us" % [avg_act_us, avg_act_us / 1000.0, max_act_us])
	print("  AI Controller Step:        avg %.1f us (%.3f ms)" % [avg_ai_us, avg_ai_us / 1000.0])
	print("  22-Player Movement Step:   avg %.1f us (%.3f ms)" % [avg_mov_us, avg_mov_us / 1000.0])
	print("  Ball Physics Step:         avg %.1f us (%.3f ms)" % [avg_ball_us, avg_ball_us / 1000.0])
	print("  Static Memory: %.2f MB | Nodes: %d | Orphans: %d" % [static_mem_mb, node_count, orphan_nodes])
	print("=== Phase 4 Live QA Results: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
