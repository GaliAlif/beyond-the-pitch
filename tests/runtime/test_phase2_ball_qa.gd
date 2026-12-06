extends Node

## Phase 2 Live Visual QA & 22-Player Ball Physics Performance Benchmark.
## Captures all 8 required visual QA screenshots and profiles 22-player physics & ball step time.

const SCREENSHOT_DIR: String = "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase2_screenshots"

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _capture: bool = true


func _ready() -> void:
	call_deferred("_detach_and_run")


func _detach_and_run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)

	_capture = not DisplayServer.get_name().to_lower().contains("headless")
	if _capture:
		DirAccess.make_dir_recursive_absolute(SCREENSHOT_DIR)

	print("=== PHASE 2 LIVE BALL PHYSICS QA (Display: %s) ===" % DisplayServer.get_name())
	await _run_qa()
	print("=== PHASE 2 LIVE QA SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("  [FAILED] %s" % f)

	SaveManager.delete_save()
	get_tree().quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		_failures.append(label)
		push_error("[FAIL] %s" % label)


func _wait_physics(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().physics_frame


func _snap(filename: String) -> void:
	if not _capture:
		return
	for _i in range(2):
		await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		var path: String = "%s/%s" % [SCREENSHOT_DIR, filename]
		var err: int = img.save_png(path)
		print("[SNAP] %s (err=%d, %dx%d)" % [path, err, img.get_width(), img.get_height()])


func _run_qa() -> void:
	SaveManager.delete_save()
	CareerManager.start_new_career("Arka Kusuma", 16, "Indonesia", "ST", "Right")
	_check(GameManager.go_to_match(), "Load 11v11 FootballMatch")
	for _i in range(6):
		await get_tree().process_frame

	var match_scene: Node = get_tree().current_scene
	var ball: MatchBall = match_scene.call("get_ball") as MatchBall
	var cam: MatchCamera = match_scene.call("get_camera") as MatchCamera
	var players_layer: Node2D = match_scene.get_node("PlayersLayer") as Node2D
	var banner: PanelContainer = match_scene.get_node("HUDLayer/HUDRoot/BannerCenter/BannerPanel") as PanelContainer
	banner.visible = false
	match_scene.set("_phase_timer", 0.01)
	await _wait_physics(4)
	_check(MatchManager.state == MatchManager.MatchState.PLAYING, "Match entered PLAYING state")

	var user_p: MatchFootballer = null
	var mate_p: MatchFootballer = null
	var opp_p: MatchFootballer = null
	var away_gk: MatchFootballer = null
	var home_team: Array[MatchFootballer] = []
	for c in players_layer.get_children():
		var fb: MatchFootballer = c as MatchFootballer
		if fb == null:
			continue
		if fb.team_id == 0:
			home_team.append(fb)
		if fb.is_user_controlled:
			user_p = fb
		elif fb.team_id == 0 and not fb.is_goalkeeper and mate_p == null:
			mate_p = fb
		elif fb.team_id == 1 and not fb.is_goalkeeper and opp_p == null:
			opp_p = fb
		elif fb.team_id == 1 and fb.is_goalkeeper:
			away_gk = fb

	cam.set_mode(MatchCamera.CameraMode.STANDARD, true)

	# 1. Ground Pass
	user_p.global_position = PitchGeometry.CENTER_SPOT + Vector2(-140.0, 0.0)
	mate_p.global_position = PitchGeometry.CENTER_SPOT + Vector2(180.0, 0.0)
	ball.global_position = user_p.global_position + Vector2(16.0, 0.0)
	ball.set_owner_player(user_p, true)
	cam.snap_to_focus()
	user_p.perform_pass(ball, home_team, Vector2.RIGHT, BallTrajectory.KickType.GROUND_PASS)
	await _wait_physics(10)
	_check(is_equal_approx(ball.height, 0.0) and ball.velocity.length() > 150.0, "Live Ground Pass rolls fast along turf")
	await _snap("01_ground_pass.png")

	# 2. Through Ball
	user_p.global_position = PitchGeometry.CENTER_SPOT + Vector2(-120.0, 80.0)
	mate_p.global_position = PitchGeometry.CENTER_SPOT + Vector2(90.0, 20.0)
	mate_p.velocity = Vector2(210.0, -25.0)
	ball.global_position = user_p.global_position + Vector2(16.0, 0.0)
	ball.set_owner_player(user_p, true)
	cam.snap_to_focus()
	user_p.perform_pass(ball, home_team, Vector2(1.0, -0.25), BallTrajectory.KickType.THROUGH_BALL)
	await _wait_physics(12)
	_check(ball.velocity.length() > 150.0, "Live Through Ball travels into attacking space")
	await _snap("02_through_ball.png")

	# 3. Lofted Pass (capture near apex to verify 2.5D shadow + elevation + halo!)
	user_p.global_position = PitchGeometry.CENTER_SPOT + Vector2(-220.0, 0.0)
	mate_p.global_position = PitchGeometry.CENTER_SPOT + Vector2(280.0, -40.0)
	ball.global_position = user_p.global_position + Vector2(16.0, 0.0)
	ball.set_owner_player(user_p, true)
	cam.snap_to_focus()
	user_p.perform_pass(ball, home_team, Vector2.RIGHT, BallTrajectory.KickType.LOFTED_PASS)
	var loft_peak: float = 0.0
	for _i in range(24):
		await _wait_physics(1)
		loft_peak = maxf(loft_peak, ball.height)
	_check(loft_peak > 60.0, "Live Lofted Pass achieves clear 2.5D aerial height (%.1f)" % loft_peak)
	await _snap("03_lofted_pass.png")

	# 4. Curling Finesse Shot
	user_p.global_position = Vector2(PitchGeometry.RIGHT_PENALTY_RECT.position.x - 30.0, PitchGeometry.CENTER_SPOT.y + 70.0)
	away_gk.global_position = Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 38.0, PitchGeometry.CENTER_SPOT.y + 30.0)
	ball.global_position = user_p.global_position + Vector2(16.0, 0.0)
	ball.set_owner_player(user_p, true)
	cam.snap_to_focus()
	user_p.perform_shoot(ball, Vector2(1.0, -0.55), BallTrajectory.KickType.FINESSE_SHOT)
	await _wait_physics(10)
	_check(absf(ball.spin.y) > 0.35 and ball.velocity.length() > 350.0, "Live Finesse Shot carries visible sidespin curve")
	await _snap("04_shot_finesse.png")

	# 5. Ball Bounce (high drop in cleared open upper wing so AI wingers holding Phase 5 width don't trap it pre-bounce)
	match_scene.set("_phase_timer", 0.0)
	banner.visible = false
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	ball.is_active = true
	ball.is_goal_scored = false
	ball.release_owner()
	var open_spot := PitchGeometry.CENTER_SPOT + Vector2(-40.0, -360.0)
	for c in players_layer.get_children():
		var fp: MatchFootballer = c as MatchFootballer
		if fp != null and fp != user_p and not fp.is_goalkeeper and fp.global_position.y < PitchGeometry.CENTER_SPOT.y + 120.0:
			fp.global_position.y = PitchGeometry.PITCH_RECT.end.y - 120.0
			fp.velocity = Vector2.ZERO
	ball.global_position = open_spot
	ball.physics.position = open_spot
	ball.physics.apply_impulse(Vector2(180.0, 10.0), 430.0, Vector3(0.0, 0.0, 0.0), 0.0, ball.config)
	user_p.global_position = open_spot + Vector2(-140.0, 40.0)
	cam.snap_to_focus()
	var bounced: bool = false
	for _i in range(110):
		await _wait_physics(1)
		if ball.physics.bounce_count >= 1 and ball.height > 20.0:
			bounced = true
			break
	_check(bounced, "Live Ball Bounce visibly rebounds with height (h=%.1f, bounces=%d)" % [ball.height, ball.physics.bounce_count])
	await _snap("05_ball_bounce.png")

	# 6. First Touch / Ball Trap (in open upper lane away from midfielders)
	user_p.global_position = PitchGeometry.CENTER_SPOT + Vector2(140.0, -260.0)
	user_p.facing_dir = Vector2.RIGHT
	user_p.pickup_block_timer = 0.0
	ball.release_owner()
	ball.global_position = user_p.global_position + Vector2(-70.0, 0.0)
	ball.physics.position = ball.global_position
	ball.physics.apply_impulse(Vector2(420.0, 0.0), 40.0, Vector3.ZERO, 6.0, ball.config)
	cam.snap_to_focus()
	var trapped: bool = false
	for _i in range(25):
		await _wait_physics(1)
		if ball.owner_player == user_p:
			trapped = true
			break
	_check(trapped, "Live First Touch traps moving pass cleanly onto turf")
	await _snap("06_first_touch_trap.png")

	# 7. Loose-Ball Recovery
	ball.release_owner()
	ball.global_position = PitchGeometry.CENTER_SPOT + Vector2(0.0, 140.0)
	ball.physics.position = ball.global_position
	ball.physics.apply_impulse(Vector2(45.0, 0.0), 0.0, Vector3.ZERO, 0.0, ball.config)
	user_p.global_position = ball.global_position + Vector2(-42.0, 0.0)
	opp_p.global_position = ball.global_position + Vector2(46.0, 0.0)
	cam.snap_to_focus()
	await _snap("07_loose_ball_recovery.png")

	# 8. Goalkeeper Interaction (shot directed straight at GK -> Catch or Parry, deterministic seed)
	seed(202605)
	away_gk.global_position = Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 42.0, PitchGeometry.CENTER_SPOT.y)
	away_gk.pickup_block_timer = 0.0
	away_gk.reflexes_attr = 100
	away_gk.handling_attr = 85
	user_p.global_position = Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 210.0, PitchGeometry.CENTER_SPOT.y)
	ball.global_position = user_p.global_position + Vector2(18.0, 0.0)
	ball.set_owner_player(user_p, true)
	cam.snap_to_focus()
	var gk_rng := RandomNumberGenerator.new()
	gk_rng.seed = 2026
	var gk_shot: Dictionary = BallTrajectory.calculate_shot(
		BallTrajectory.KickType.NORMAL_SHOT,
		user_p.global_position,
		away_gk.global_position,
		BallInteractionSystem.extract_player_attrs(user_p),
		ball.config,
		1,
		gk_rng
	)
	ball.apply_kick_result(gk_shot, user_p)
	var gk_interacted: bool = false
	for _i in range(35):
		await _wait_physics(1)
		if ball.owner_player == away_gk or ball.last_touch_player == away_gk:
			gk_interacted = true
			break
	_check(gk_interacted, "Live Goalkeeper interacts with shot (catch or parry rebound)")
	await _snap("08_goalkeeper_interaction.png")

	# 9. 22-Player Ball Physics Performance Benchmark (150 frames)
	ball.reset_to_center()
	ball.is_active = true
	cam.set_mode(MatchCamera.CameraMode.WIDE, true)
	var start_usec: int = Time.get_ticks_usec()
	var phys_sum: float = 0.0
	var phys_max: float = 0.0
	var ball_usec_sum: float = 0.0
	var ball_usec_max: int = 0
	var max_mem: float = 0.0
	var max_nodes: float = 0.0
	for _s in range(150):
		await get_tree().process_frame
		var pm: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		phys_sum += pm
		phys_max = maxf(phys_max, pm)
		var bu: int = ball.get_last_physics_usec()
		ball_usec_sum += float(bu)
		ball_usec_max = maxi(ball_usec_max, bu)
		max_mem = maxf(max_mem, Performance.get_monitor(Performance.MEMORY_STATIC))
		max_nodes = maxf(max_nodes, Performance.get_monitor(Performance.OBJECT_NODE_COUNT))

	var elapsed_s: float = float(Time.get_ticks_usec() - start_usec) / 1000000.0
	print("=== PHASE 2 22-PLAYER BALL PHYSICS BENCHMARK ===")
	print("Wall FPS (150 frames in %.2fs): %.1f FPS" % [elapsed_s, 150.0 / maxf(0.001, elapsed_s)])
	print("Total Physics Frame: avg=%.3f ms, max=%.3f ms" % [phys_sum / 150.0, phys_max])
	print("Ball Physics Step: avg=%.1f us (%.4f ms), max=%d us" % [ball_usec_sum / 150.0, (ball_usec_sum / 150.0) / 1000.0, ball_usec_max])
	print("Static Memory peak: %.2f MB | Peak Nodes: %d | Orphans: %d" % [
		max_mem / (1024.0 * 1024.0),
		int(max_nodes),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	])
