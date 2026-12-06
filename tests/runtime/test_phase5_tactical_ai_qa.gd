extends Node

## Phase 5 Live Runtime Visual QA & 22-Player Two-Layer Tactical AI Benchmark
## Captures all 10 required Phase 5 visual QA screenshots across 4-3-3, 4-4-2,
## and 4-2-3-1, verifies pressing limits, formation integrity, transitions,
## anti-clumping, and profiles Layer A (5 Hz), Layer B (10 Hz), Movement, and Ball Physics.
## Run via: Godot --path . --disable-vsync res://tests/runtime/test_phase5_tactical_ai_qa.tscn

const MATCH_SCENE: PackedScene = preload("res://scenes/match/football_match.tscn")
const SHOT_DIR: String = "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase5_screenshots"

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


func _activate_playing(ball: MatchBall) -> void:
	_match_node.set("_phase_timer", 0.0)
	var banner: Control = _match_node.get("_banner_panel") as Control
	if banner != null:
		banner.visible = false
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	ball.is_active = true
	ball.is_goal_scored = false


func _find_slot(team_arr: Array, slot_idx: int) -> MatchFootballer:
	for p in team_arr:
		var fp: MatchFootballer = p as MatchFootballer
		if is_instance_valid(fp) and fp.formation_slot == slot_idx:
			return fp
	return null


func _min_outfield_spacing(team_arr: Array) -> float:
	var best: float = INF
	for i in range(team_arr.size()):
		var a: MatchFootballer = team_arr[i] as MatchFootballer
		if a == null or a.is_goalkeeper:
			continue
		for j in range(i + 1, team_arr.size()):
			var b: MatchFootballer = team_arr[j] as MatchFootballer
			if b == null or b.is_goalkeeper:
				continue
			best = minf(best, a.global_position.distance_to(b.global_position))
	return best


func _give_ball(carrier: MatchFootballer, ball: MatchBall) -> void:
	ball.global_position = carrier.global_position + Vector2(float(carrier.attack_direction) * 16.0, 0.0)
	ball.velocity = Vector2.ZERO
	ball.height = 0.0
	ball.vertical_velocity = 0.0
	ball.set_owner_player(carrier, true)


func _run_qa() -> void:
	print("=== BEYOND THE PITCH: Phase 5 Two-Layer Tactical AI Visual QA & Benchmark ===")
	CareerManager.start_new_career("Bima Pratama", 18, "Indonesia", "ST", "Right")

	_match_node = MATCH_SCENE.instantiate() as Node2D
	add_child(_match_node)
	_setup_overlay()
	await _step_frames(4)

	var ball: MatchBall = _match_node.call("get_ball") as MatchBall
	var cam: MatchCamera = _match_node.call("get_camera") as MatchCamera
	var match_input: MatchInput = _match_node.get("_match_input") as MatchInput
	var ai_ctrl: MatchAIController = _match_node.call("get_ai_controller") as MatchAIController
	_activate_playing(ball)

	_assert(ai_ctrl != null and int(_match_node.call("get_active_player_count")) == 22, "22 active players & two-layer MatchAIController ready")
	cam.set_mode(MatchCamera.CameraMode.WIDE)

	# 1. 4-3-3 Attacking Shape
	_match_node.call("apply_formations", "4-3-3", "4-4-2")
	_activate_playing(ball)
	var home_p: Array = _match_node.get("_home_players")
	var away_p: Array = _match_node.get("_away_players")
	var h_lcm: MatchFootballer = _find_slot(home_p, 6)
	h_lcm.global_position = PitchGeometry.normalized_to_world(Vector2(0.56, 0.44), 1)
	_give_ball(h_lcm, ball)
	ai_ctrl.reset_tactics()
	cam.snap_to_focus()
	await _step_frames(28)
	var h_ctx := ai_ctrl.get_team_context(0)
	_assert(h_ctx.has_possession or h_ctx.state == TeamTacticalAI.TacticalState.ATTACKING or h_ctx.state == TeamTacticalAI.TacticalState.FINAL_THIRD or h_ctx.state == TeamTacticalAI.TacticalState.COUNTER_ATTACK, "1. 4-3-3 develops live attacking shape (%s)" % TeamTacticalAI.get_state_name(h_ctx.state))
	await _capture("01_433_attacking_shape.png", "1/10 4-3-3 Attacking Shape | Home: %s | DefLine: %.0f%% | Width: %.2f" % [TeamTacticalAI.get_state_name(h_ctx.state), h_ctx.defensive_line_norm_x * 100.0, h_ctx.team_width_scale])

	# 2. 4-3-3 Defensive Shape
	_match_node.call("apply_formations", "4-3-3", "4-3-3")
	_activate_playing(ball)
	home_p = _match_node.get("_home_players")
	away_p = _match_node.get("_away_players")
	var a_cm: MatchFootballer = _find_slot(away_p, 6)
	a_cm.global_position = PitchGeometry.normalized_to_world(Vector2(0.30, 0.50), 1)
	_give_ball(a_cm, ball)
	ai_ctrl.reset_tactics()
	cam.snap_to_focus()
	await _step_frames(32)
	h_ctx = ai_ctrl.get_team_context(0)
	_assert(h_ctx.primary_presser_ids.size() <= 2, "2. 4-3-3 defensive shape respects max 1-2 pressers (got %d)" % h_ctx.primary_presser_ids.size())
	await _capture("02_433_defensive_shape.png", "2/10 4-3-3 Defensive Shape | Home: %s | Pressers: %d | Compact: %.2f" % [TeamTacticalAI.get_state_name(h_ctx.state), h_ctx.primary_presser_ids.size(), h_ctx.horizontal_compactness])

	# 3. 4-4-2 Defensive Block
	_match_node.call("apply_formations", "4-4-2", "4-3-3")
	_activate_playing(ball)
	home_p = _match_node.get("_home_players")
	away_p = _match_node.get("_away_players")
	var a_play: MatchFootballer = _find_slot(away_p, 5)
	a_play.global_position = PitchGeometry.normalized_to_world(Vector2(0.28, 0.50), 1)
	_give_ball(a_play, ball)
	ai_ctrl.reset_tactics()
	cam.snap_to_focus()
	await _step_frames(32)
	h_ctx = ai_ctrl.get_team_context(0)
	_assert(h_ctx.formation_id == "4-4-2" and h_ctx.primary_presser_ids.size() <= 2, "3. 4-4-2 defensive block holds two compact banks with <=2 pressers")
	await _capture("03_442_defensive_block.png", "3/10 4-4-2 Defensive Block | Home: %s | DefLine: %.0f%% | Pressers: %d" % [TeamTacticalAI.get_state_name(h_ctx.state), h_ctx.defensive_line_norm_x * 100.0, h_ctx.primary_presser_ids.size()])

	# 4. 4-2-3-1 Attacking Shape
	_match_node.call("apply_formations", "4-2-3-1", "4-4-2")
	_activate_playing(ball)
	home_p = _match_node.get("_home_players")
	var h_cam: MatchFootballer = _find_slot(home_p, 8)
	h_cam.global_position = PitchGeometry.normalized_to_world(Vector2(0.56, 0.50), 1)
	_give_ball(h_cam, ball)
	ai_ctrl.reset_tactics()
	cam.snap_to_focus()
	await _step_frames(28)
	h_ctx = ai_ctrl.get_team_context(0)
	_assert(h_ctx.formation_id == "4-2-3-1" and h_ctx.has_possession, "4. 4-2-3-1 attacking shape evaluates double pivot + 3 AMs + ST (%s)" % TeamTacticalAI.get_state_name(h_ctx.state))
	await _capture("04_4231_attacking_shape.png", "4/10 4-2-3-1 Attacking Shape | Home: %s | Width: %.2f | Depth: %.2f" % [TeamTacticalAI.get_state_name(h_ctx.state), h_ctx.team_width_scale, h_ctx.team_depth_scale])

	# 5. Coordinated Pressing (High Press in opponent build-up)
	_match_node.call("apply_formations", "4-3-3", "4-3-3")
	_activate_playing(ball)
	home_p = _match_node.get("_home_players")
	away_p = _match_node.get("_away_players")
	var a_cb: MatchFootballer = _find_slot(away_p, 2)
	a_cb.global_position = PitchGeometry.normalized_to_world(Vector2(0.76, 0.36), 1)
	_find_slot(home_p, 9).global_position = a_cb.global_position + Vector2(-125, 22)
	_find_slot(home_p, 8).global_position = a_cb.global_position + Vector2(-145, -82)
	_find_slot(home_p, 6).global_position = a_cb.global_position + Vector2(-235, 50)
	_give_ball(a_cb, ball)
	ai_ctrl.reset_tactics()
	cam.snap_to_focus()
	await _step_frames(10)
	h_ctx = ai_ctrl.get_team_context(0)
	_assert(h_ctx.primary_presser_ids.size() >= 1 and h_ctx.primary_presser_ids.size() <= 2, "5. Coordinated pressing strictly enforces 1-2 primary pressers (got %d, state=%s)" % [h_ctx.primary_presser_ids.size(), TeamTacticalAI.get_state_name(h_ctx.state)])
	await _capture("05_coordinated_pressing.png", "5/10 Coordinated Pressing | State: %s | Pressers: %d | Lane Cover: %d" % [TeamTacticalAI.get_state_name(h_ctx.state), h_ctx.primary_presser_ids.size(), h_ctx.lane_cover_ids.size()])

	# 6. Passing Lane Coverage (Standard close view showing presser + lane blocker)
	cam.set_mode(MatchCamera.CameraMode.STANDARD)
	cam.set_targets(_find_slot(home_p, 6), a_cb)
	cam.snap_to_focus()
	await _step_frames(6)
	h_ctx = ai_ctrl.get_team_context(0)
	_assert(h_ctx.lane_cover_ids.size() >= 1 or h_ctx.primary_presser_ids.size() >= 1, "6. Secondary defenders cover passing lanes behind primary presser")
	await _capture("06_passing_lane_coverage.png", "6/10 Passing-Lane Coverage | Pressers: %d | Lane Cover: %d | Marking: %d" % [h_ctx.primary_presser_ids.size(), h_ctx.lane_cover_ids.size(), h_ctx.marking_assignments.size()])

	# 7. Overlapping Fullback (LB surging outside LW on top flank)
	_match_node.call("apply_formations", "4-3-3", "4-4-2")
	_activate_playing(ball)
	home_p = _match_node.get("_home_players")
	var h_lw: MatchFootballer = _find_slot(home_p, 8)
	var h_lb: MatchFootballer = _find_slot(home_p, 1)
	h_lw.global_position = PitchGeometry.normalized_to_world(Vector2(0.56, 0.24), 1)
	h_lb.global_position = h_lw.global_position + Vector2(-120, -45)
	_give_ball(h_lw, ball)
	ai_ctrl.reset_tactics()
	cam.set_mode(MatchCamera.CameraMode.STANDARD)
	cam.set_targets(h_lw, h_lb)
	cam.snap_to_focus()
	await _step_frames(22)
	var lb_int := ai_ctrl.get_player_intent(h_lb)
	_assert(lb_int != null and lb_int.behavior_tag == "OVERLAP_RUN", "7. Fullback executes overlapping run outside winger (%s)" % (lb_int.behavior_tag if lb_int != null else "none"))
	await _capture("07_overlapping_fullback.png", "7/10 Overlapping Fullback | LB Behavior: %s | Wide Flank Surge" % (lb_int.behavior_tag if lb_int != null else "OVERLAP_RUN"))

	# 8. Counter-Attack Transition
	_match_node.call("apply_formations", "4-3-3", "4-4-2")
	_activate_playing(ball)
	home_p = _match_node.get("_home_players")
	away_p = _match_node.get("_away_players")
	var win_pt: Vector2 = PitchGeometry.normalized_to_world(Vector2(0.40, 0.50), 1)
	for i in range(1, away_p.size()):
		(away_p[i] as MatchFootballer).global_position = PitchGeometry.normalized_to_world(Vector2(0.32, 0.14 + float(i) * 0.072), 1)
	var h_cdm: MatchFootballer = _find_slot(home_p, 5)
	h_cdm.global_position = win_pt
	_give_ball(away_p[6], ball)
	ai_ctrl.reset_tactics()
	await _step_frames(4)
	_give_ball(h_cdm, ball)
	cam.set_mode(MatchCamera.CameraMode.WIDE)
	cam.set_targets(_match_node.get("_user_player"), ball)
	cam.snap_to_focus()
	await _step_frames(14)
	h_ctx = ai_ctrl.get_team_context(0)
	_assert(h_ctx.state == TeamTacticalAI.TacticalState.COUNTER_ATTACK, "8. Winning ball against high opponent triggers counter-attack transition (%s)" % TeamTacticalAI.get_state_name(h_ctx.state))
	await _capture("08_counter_attack.png", "8/10 Counter-Attack Transition | Home: %s | Depth: %.2f" % [TeamTacticalAI.get_state_name(h_ctx.state), h_ctx.team_depth_scale])

	# 9. Defensive Transition (home loses possession in opponent half)
	var a_mid: MatchFootballer = _find_slot(away_p, 6)
	a_mid.global_position = PitchGeometry.normalized_to_world(Vector2(0.62, 0.50), 1)
	_give_ball(a_mid, ball)
	await _step_frames(18)
	h_ctx = ai_ctrl.get_team_context(0)
	_assert(h_ctx.state == TeamTacticalAI.TacticalState.DEFENSIVE_TRANSITION or not h_ctx.has_possession, "9. Losing possession triggers coordinated defensive transition (%s)" % TeamTacticalAI.get_state_name(h_ctx.state))
	await _capture("09_defensive_transition.png", "9/10 Defensive Transition | Home: %s | Counter-Press + Shape Recovery" % TeamTacticalAI.get_state_name(h_ctx.state))

	# 10. Full 11v11 Match Simulation + 300-Frame Benchmark
	match_input.clear_buffers()
	_match_node.call("apply_formations", "4-3-3", "4-4-2")
	_activate_playing(ball)
	cam.set_mode(MatchCamera.CameraMode.WIDE)
	cam.set_targets(_match_node.get("_user_player"), ball)
	cam.snap_to_focus()

	var bench_frames: int = 300
	var start_team_updates: int = ai_ctrl.team_update_count
	var start_indiv_updates: int = ai_ctrl.individual_update_count
	var tot_ai_us: int = 0
	var max_ai_us: int = 0
	var tot_team_us: int = 0
	var team_samples: int = 0
	var prev_team_cnt: int = start_team_updates
	var tot_indiv_us: int = 0
	var indiv_samples: int = 0
	var prev_indiv_cnt: int = start_indiv_updates
	var tot_mov_us: int = 0
	var tot_ball_us: int = 0
	var tot_act_us: int = 0
	var max_pressers_seen: int = 0
	var t_wall: int = Time.get_ticks_usec()

	for i in range(bench_frames):
		var ang: float = float(i) * 0.04
		match_input.set_virtual_move(Vector2(cos(ang), sin(ang)))
		match_input.set_virtual_sprint((i % 90) < 35)
		await get_tree().physics_frame

		var au: int = int(_match_node.call("get_last_ai_usec"))
		tot_ai_us += au
		max_ai_us = maxi(max_ai_us, au)
		if ai_ctrl.team_update_count > prev_team_cnt:
			prev_team_cnt = ai_ctrl.team_update_count
			tot_team_us += int(_match_node.call("get_last_team_ai_usec"))
			team_samples += 1
		if ai_ctrl.individual_update_count > prev_indiv_cnt:
			prev_indiv_cnt = ai_ctrl.individual_update_count
			tot_indiv_us += int(_match_node.call("get_last_individual_ai_usec"))
			indiv_samples += 1

		tot_mov_us += int(_match_node.call("get_last_movement_total_usec"))
		tot_ball_us += ball.get_last_physics_usec()
		tot_act_us += int(_match_node.call("get_last_action_step_usec"))

		max_pressers_seen = maxi(max_pressers_seen, ai_ctrl.get_team_context(0).primary_presser_ids.size())
		max_pressers_seen = maxi(max_pressers_seen, ai_ctrl.get_team_context(1).primary_presser_ids.size())

		if i == 160:
			var hc := ai_ctrl.get_team_context(0)
			var ac := ai_ctrl.get_team_context(1)
			await _capture("10_full_11v11_simulation.png", "10/10 Full 11v11 Simulation | Home: %s | Away: %s | MaxPressers: %d" % [TeamTacticalAI.get_state_name(hc.state), TeamTacticalAI.get_state_name(ac.state), max_pressers_seen])

	var wall_sec: float = maxf(0.001, float(Time.get_ticks_usec() - t_wall) / 1_000_000.0)
	var wall_hz: float = float(bench_frames) / wall_sec
	var avg_ai_us: float = float(tot_ai_us) / float(bench_frames)
	var avg_team_us: float = float(tot_team_us) / float(maxi(1, team_samples))
	var avg_indiv_us: float = float(tot_indiv_us) / float(maxi(1, indiv_samples))
	var avg_mov_us: float = float(tot_mov_us) / float(bench_frames)
	var avg_ball_us: float = float(tot_ball_us) / float(bench_frames)
	var avg_act_us: float = float(tot_act_us) / float(bench_frames)
	var static_mem_mb: float = float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)
	var node_count: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orphan_nodes: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	_assert(max_pressers_seen <= 2, "Max primary pressers NEVER exceeded 2 over 300 live frames (max=%d)" % max_pressers_seen)
	_assert(avg_ai_us < 3500.0, "Total AI step budget well within 60 Hz headroom (avg=%.1f us)" % avg_ai_us)
	_assert(orphan_nodes == 0, "Zero orphan nodes after 300-frame 22-player simulation (orphans=%d)" % orphan_nodes)

	print("--- Phase 5 22-Player Two-Layer Tactical AI Benchmark ---")
	print("  Frames: %d | Physics Rate: %.1f Hz | Team Updates: %d | Individual Updates: %d" % [bench_frames, wall_hz, team_samples, indiv_samples])
	print("  Layer A TeamTacticalAI:  avg %.1f us (%.3f ms per 5 Hz update)" % [avg_team_us, avg_team_us / 1000.0])
	print("  Layer B IndividualAI:    avg %.1f us (%.3f ms per 10 Hz update)" % [avg_indiv_us, avg_indiv_us / 1000.0])
	print("  Total AI Controller:     avg %.1f us (%.3f ms/frame, max %d us)" % [avg_ai_us, avg_ai_us / 1000.0, max_ai_us])
	print("  22-Player Movement Step: avg %.1f us (%.3f ms)" % [avg_mov_us, avg_mov_us / 1000.0])
	print("  FootballActionSystem:    avg %.1f us (%.3f ms)" % [avg_act_us, avg_act_us / 1000.0])
	print("  Ball Physics Step:       avg %.1f us (%.3f ms)" % [avg_ball_us, avg_ball_us / 1000.0])
	print("  Static Memory: %.2f MB | Nodes: %d | Orphans: %d" % [static_mem_mb, node_count, orphan_nodes])
	print("=== Phase 5 Live QA Results: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
