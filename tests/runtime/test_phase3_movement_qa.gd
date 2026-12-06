extends Node

## Phase 3 Live Runtime Visual QA & 22-Player Locomotion Performance Benchmark
## Verifies all Phase 3 locomotion behaviors in a real 11v11 FootballMatch scene,
## captures all 9 required screenshots, and prints full performance telemetry.
## Run via: Godot --path . res://tests/runtime/test_phase3_movement_qa.tscn

const MATCH_SCENE: PackedScene = preload("res://scenes/match/football_match.tscn")
const SHOT_DIR: String = "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase3_screenshots"

var _passed: int = 0
var _failed: int = 0
var _match_node: Node2D = null
var _overlay_layer: CanvasLayer = null
var _trail_drawer: Control = null
var _trail_points: PackedVector2Array = PackedVector2Array()
var _trail_color: Color = Color(0.99, 0.84, 0.22, 0.85)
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


func _capture(filename: String, caption: String) -> void:
	if _caption_label != null:
		_caption_label.text = caption
		_caption_label.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		var out_path: String = "%s/%s" % [SHOT_DIR, filename]
		var err: Error = img.save_png(out_path)
		_assert(err == OK, "Saved screenshot %s" % filename)
	else:
		_assert(false, "Viewport image valid for %s" % filename)


func _setup_overlay() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 100
	add_child(_overlay_layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(16, 76)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.09, 0.14, 0.86)
	style.border_color = Color(0.95, 0.78, 0.24, 0.90)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	_overlay_layer.add_child(panel)

	_caption_label = Label.new()
	_caption_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	_caption_label.add_theme_font_size_override("font_size", 15)
	panel.add_child(_caption_label)


func _stage_open_lane(user_p: MatchFootballer, ball: MatchBall, start_pos: Vector2, give_ball: bool) -> void:
	# Push AI players away from the upper open wing lane so kinematics captures are deterministic
	var all_p: Array = _match_node.get("_all_players")
	for p in all_p:
		if is_instance_valid(p) and p != user_p:
			var fp: MatchFootballer = p as MatchFootballer
			if fp.global_position.y < 640.0 and not fp.is_goalkeeper:
				fp.global_position.y = 860.0 + fmod(float(fp.formation_slot) * 37.0, 260.0)
				fp.velocity = Vector2.ZERO
				fp.movement.reset(Vector2(float(fp.attack_direction), 0.0), fp.match_stamina)

	user_p.global_position = start_pos
	user_p.velocity = Vector2.ZERO
	user_p.movement.reset(Vector2.RIGHT, 100.0)
	user_p.pickup_block_timer = 0.0
	user_p.stun_timer = 0.0
	user_p.tackle_lunge_timer = 0.0
	if _match_node.has_method("get_control_manager") and _match_node.get_control_manager() != null:
		var cm: PlayerControlManager = _match_node.call("get_control_manager") as PlayerControlManager
		cm.switching.auto_cooldown_timer = 99.0
		if cm.controlled_player != user_p:
			cm.resolver.assign_control(_match_node.get("_home_players"), cm.controlled_player, user_p, _match_node.call("get_ai_controller"), 0.0)
			cm.controlled_player = user_p
			_match_node.call("_sync_controlled_player_state")

	if give_ball:
		ball.is_active = true
		ball.is_goal_scored = false
		ball.global_position = start_pos + Vector2(18.0, 0.0)
		ball.velocity = Vector2.ZERO
		ball.set_owner_player(user_p, true)
	else:
		ball.release_owner()
		ball.global_position = Vector2(1850.0, 1020.0)
		ball.velocity = Vector2.ZERO
		ball.is_active = false
		ball.is_goal_scored = false


func _run_qa() -> void:
	print("=== BEYOND THE PITCH: Phase 3 Live Visual QA & Benchmark ===")
	CareerManager.start_new_career("Raka Pratama", 17, "Indonesia", "ST", "Right")
	CareerManager.player.pace = 74
	CareerManager.player.agility = 72
	CareerManager.player.strength = 68
	CareerManager.player.stamina = 74
	CareerManager.player.dribbling = 72

	_match_node = MATCH_SCENE.instantiate() as Node2D
	add_child(_match_node)
	_setup_overlay()
	await _step_frames(4)

	# Skip kickoff banner cleanly into PLAYING state
	_match_node.set("_phase_timer", 0.0)
	var banner: Control = _match_node.get("_banner_panel") as Control
	if banner != null:
		banner.visible = false
	MatchManager.set_state(MatchManager.MatchState.PLAYING)

	var ball: MatchBall = _match_node.call("get_ball") as MatchBall
	var cam: MatchCamera = _match_node.call("get_camera") as MatchCamera
	var match_input: MatchInput = _match_node.get("_match_input") as MatchInput
	var user_p: MatchFootballer = _match_node.get("_user_player") as MatchFootballer
	var all_players: Array = _match_node.get("_all_players")

	_assert(all_players.size() == 22, "Active 11v11 player count is 22 (got %d)" % all_players.size())
	_assert(user_p != null and user_p.movement != null, "User footballer initialized with PlayerMovementComponent")

	cam.set_mode(MatchCamera.CameraMode.STANDARD)

	# 1. Standing -> Jogging (solo player framing so user character is centered clearly)
	cam.set_targets(user_p, user_p)
	_stage_open_lane(user_p, ball, Vector2(680.0, 360.0), false)
	cam.snap_to_focus()
	match_input.clear_buffers()
	match_input.set_virtual_move(Vector2(0.68, 0.0))
	match_input.set_virtual_sprint(false)
	await _step_frames(22)
	var jog_speed: float = user_p.velocity.length()
	_assert(jog_speed > 80.0 and jog_speed < 200.0, "Standing -> jogging builds smooth jog velocity (%.1f)" % jog_speed)
	await _capture("01_standing_to_jogging.png", "1/9 Standing -> Jogging | State: %s | Speed: %.0f | Stamina: %.0f%%" % [user_p.movement.get_state_name(), jog_speed, user_p.match_stamina])

	# 2. Jogging -> Sprinting
	match_input.set_virtual_move(Vector2(1.0, 0.0))
	match_input.set_virtual_sprint(true)
	await _step_frames(52)
	var sprint_speed: float = user_p.velocity.length()
	_assert(sprint_speed > jog_speed * 1.45, "Jogging -> sprinting accelerates cleanly above jog speed (%.1f vs %.1f)" % [sprint_speed, jog_speed])
	_assert(user_p.match_stamina < 95.0, "Sprinting drains stamina live on HUD (%.1f)" % user_p.match_stamina)
	await _capture("02_jogging_to_sprinting.png", "2/9 Jogging -> Sprinting | State: %s | Speed: %.0f | Stamina: %.0f%%" % [user_p.movement.get_state_name(), sprint_speed, user_p.match_stamina])

	# 3. Sprint Braking
	match_input.set_virtual_move(Vector2(-1.0, 0.0))
	match_input.set_virtual_sprint(false)
	var saw_brake: bool = false
	for _i in range(6):
		await _step_frames(1)
		if user_p.movement_state == PlayerMovementState.State.BRAKING:
			saw_brake = true
			break
	var brake_speed: float = user_p.velocity.length()
	_assert(saw_brake, "Opposite input at sprint triggers live BRAKING state")
	await _capture("03_sprint_braking.png", "3/9 Sprint Braking | State: %s | Speed: %.0f -> Braking!" % [user_p.movement.get_state_name(), brake_speed])

	# 4. Sharp Directional Changes
	_stage_open_lane(user_p, ball, Vector2(720.0, 360.0), false)
	cam.snap_to_focus()
	match_input.set_virtual_move(Vector2(1.0, 0.0))
	match_input.set_virtual_sprint(true)
	await _step_frames(45)
	match_input.set_virtual_move(Vector2(0.0, 1.0))
	var saw_turn: bool = false
	for _i in range(8):
		await _step_frames(1)
		if user_p.movement_state == PlayerMovementState.State.TURNING:
			saw_turn = true
			break
	_assert(saw_turn, "Sharp 90-degree directional cut at sprint triggers TURNING state")
	await _capture("04_sharp_directional_changes.png", "4/9 Sharp Directional Cut | State: %s | Speed: %.0f | Turning Arc" % [user_p.movement.get_state_name(), user_p.velocity.length()])

	# 5. Dribbling While Running (restore dual player+ball camera tracking)
	cam.set_targets(user_p, ball)
	_stage_open_lane(user_p, ball, Vector2(680.0, 360.0), true)
	cam.snap_to_focus()
	match_input.set_virtual_move(Vector2(1.0, 0.0))
	match_input.set_virtual_sprint(false)
	await _step_frames(42)
	var drib_run_spd: float = user_p.velocity.length()
	var drib_ball_dist: float = user_p.global_position.distance_to(ball.global_position)
	_assert(ball.owner_player == user_p and drib_ball_dist < 38.0, "Controlled running dribble maintains ball pocket (dist=%.1f)" % drib_ball_dist)
	await _capture("05_dribbling_running.png", "5/9 Dribbling (Running) | State: %s | Speed: %.0f | Ball Gap: %.1f" % [user_p.movement.get_state_name(), drib_run_spd, drib_ball_dist])

	# 6. Dribbling While Sprinting
	match_input.set_virtual_move(Vector2(1.0, 0.0))
	match_input.set_virtual_sprint(true)
	await _step_frames(44)
	var drib_sprint_spd: float = user_p.velocity.length()
	var drib_sprint_dist: float = user_p.global_position.distance_to(ball.global_position)
	_assert(drib_sprint_spd > drib_run_spd * 1.18, "Sprint dribbling runs clearly faster than normal dribble (%.1f vs %.1f)" % [drib_sprint_spd, drib_run_spd])
	await _capture("06_dribbling_sprinting.png", "6/9 Dribbling (Sprinting) | State: %s | Speed: %.0f | Ball Gap: %.1f" % [user_p.movement.get_state_name(), drib_sprint_spd, drib_sprint_dist])

	# Bonus live shielding verification
	match_input.set_virtual_sprint(false)
	match_input.set_virtual_shield(true)
	match_input.set_virtual_move(Vector2(0.85, 0.15).normalized())
	await _step_frames(18)
	_assert(user_p.is_shielding and user_p.velocity.length() < drib_run_spd * 0.72, "Live shielding reduces mobility and activates protective state (spd=%.1f)" % user_p.velocity.length())
	match_input.set_virtual_shield(false)

	# 7. Low-Stamina Movement
	cam.set_targets(user_p, user_p)
	_stage_open_lane(user_p, ball, Vector2(760.0, 360.0), false)
	user_p.match_stamina = 9.0
	user_p.movement.stamina_component.fatigue = 0.65
	user_p.movement.stamina_component.is_exhausted = true
	cam.snap_to_focus()
	match_input.set_virtual_move(Vector2(1.0, 0.0))
	match_input.set_virtual_sprint(true)
	await _step_frames(32)
	var tired_spd: float = user_p.velocity.length()
	_assert(tired_spd < sprint_speed * 0.72, "Low stamina + fatigue visibly slows player live (%.1f vs sprint %.1f)" % [tired_spd, sprint_speed])
	await _capture("07_low_stamina_movement.png", "7/9 Low-Stamina Movement | State: %s | Speed: %.0f | Stamina: %.0f%% (Exhausted)" % [user_p.movement.get_state_name(), tired_spd, user_p.match_stamina])

	# 8. AI Player Movement (restore dual tracking & reset to kickoff formation)
	if _match_node.has_method("get_control_manager") and _match_node.get_control_manager() != null:
		(_match_node.call("get_control_manager") as PlayerControlManager).switching.auto_cooldown_timer = 0.0
	cam.set_targets(user_p, ball)
	match_input.clear_buffers()
	_match_node.call("_reset_positions_for_kickoff")
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	ball.is_active = true
	match_input.set_virtual_move(Vector2(0.4, 0.2).normalized())
	await _step_frames(75)

	var moving_ai_count: int = 0
	var out_of_bounds_count: int = 0
	for p in all_players:
		var fp: MatchFootballer = p as MatchFootballer
		if not PitchGeometry.PITCH_RECT.grow(1.0).has_point(fp.global_position):
			out_of_bounds_count += 1
		if not fp.is_user_controlled and fp.velocity.length() > 15.0:
			moving_ai_count += 1
	_assert(moving_ai_count >= 12, "AI players actively locomote via shared movement system (%d/21 moving)" % moving_ai_count)
	_assert(out_of_bounds_count == 0, "All 22 players stay strictly within pitch boundaries (oob=%d)" % out_of_bounds_count)
	await _capture("08_ai_player_movement.png", "8/9 AI Player Movement | %d/21 AI Moving via Shared Locomotion | 0 OOB" % moving_ai_count)

	# 9. Full 22-Player Match Simulation + 300-Frame Benchmark (Wide Camera + Minimap)
	cam.set_mode(MatchCamera.CameraMode.WIDE)
	cam.snap_to_focus()
	var touch_ctrl: Control = _match_node.get("_touch_controls") as Control
	var prev_touch_vis: bool = touch_ctrl.visible if touch_ctrl != null else false
	if touch_ctrl != null:
		touch_ctrl.visible = false

	var bench_frames: int = 300
	var total_move_usec: int = 0
	var max_move_usec: int = 0
	var total_ai_usec: int = 0
	var total_ball_usec: int = 0
	var max_frame_ms: float = 0.0
	var t_wall_start: int = Time.get_ticks_usec()
	var prev_tick: int = t_wall_start

	for i in range(bench_frames):
		# Drive realistic user steering during live 22-player play
		var angle: float = float(i) * 0.045
		match_input.set_virtual_move(Vector2(cos(angle), sin(angle)))
		match_input.set_virtual_sprint((i % 90) < 40)
		await get_tree().physics_frame

		var now_tick: int = Time.get_ticks_usec()
		var dt_ms: float = float(now_tick - prev_tick) / 1000.0
		prev_tick = now_tick
		if i > 5:
			max_frame_ms = maxf(max_frame_ms, dt_ms)

		var move_us: int = int(_match_node.call("get_last_movement_total_usec"))
		var ai_us: int = int(_match_node.call("get_last_ai_usec"))
		var ball_us: int = ball.get_last_physics_usec()
		total_move_usec += move_us
		max_move_usec = maxi(max_move_usec, move_us)
		total_ai_usec += ai_us
		total_ball_usec += ball_us

		if i == 150:
			await _capture("09_22_player_match_simulation.png", "9/9 22-Player Live Match Simulation (11v11 Wide View + Tactical Minimap)")

	var wall_sec: float = maxf(0.001, float(Time.get_ticks_usec() - t_wall_start) / 1_000_000.0)
	var wall_fps: float = float(bench_frames) / wall_sec
	var avg_move_usec: float = float(total_move_usec) / float(bench_frames)
	var avg_ai_usec: float = float(total_ai_usec) / float(bench_frames)
	var avg_ball_usec: float = float(total_ball_usec) / float(bench_frames)
	var static_mem_mb: float = float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)
	var node_count: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orphan_nodes: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	if touch_ctrl != null:
		touch_ctrl.visible = prev_touch_vis

	_assert(avg_move_usec < 2000.0, "22-player movement budget well under 2.0ms (avg=%.1f us, max=%d us)" % [avg_move_usec, max_move_usec])
	_assert(orphan_nodes == 0, "Zero orphan nodes after 300-frame 22-player simulation (orphans=%d)" % orphan_nodes)

	print("--- Phase 3 22-Player Benchmark Summary ---")
	print("  Frames: %d | Wall FPS: %.1f | Max Frame Delta: %.2f ms" % [bench_frames, wall_fps, max_frame_ms])
	print("  22-Player Movement Step: avg %.1f us (%.3f ms), max %d us" % [avg_move_usec, avg_move_usec / 1000.0, max_move_usec])
	print("  AI Controller Step:      avg %.1f us (%.3f ms)" % [avg_ai_usec, avg_ai_usec / 1000.0])
	print("  Ball Physics Step:       avg %.1f us (%.3f ms)" % [avg_ball_usec, avg_ball_usec / 1000.0])
	print("  Static Memory: %.2f MB | Nodes: %d | Orphans: %d" % [static_mem_mb, node_count, orphan_nodes])

	print("=== Phase 3 Live QA Results: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
