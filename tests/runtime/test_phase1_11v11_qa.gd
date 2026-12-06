extends Node

## Phase 1 Runtime Visual QA & Performance Test:
## Tests 11v11 spawning across 4-3-3, 4-4-2, and 4-2-3-1, MatchCamera bounds/modes,
## TacticalMinimap 22-player mapping, 22-player FPS/memory, and captures all 7 Phase 1 screenshots.

const SCREENSHOT_DIR: String = "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase1_screenshots"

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

	print("=== PHASE 1 RUNTIME 11v11 QA (Display: %s) ===" % DisplayServer.get_name())
	await _run_suite()
	print("=== PHASE 1 RUNTIME SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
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


func _wait_frames(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _wait_physics(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().physics_frame


func _snap(filename: String) -> void:
	if not _capture:
		return
	await _wait_frames(4)
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		var path: String = "%s/%s" % [SCREENSHOT_DIR, filename]
		var err: int = img.save_png(path)
		print("[SNAP] %s (err=%d, %dx%d)" % [path, err, img.get_width(), img.get_height()])


func _validate_22_spawned(match_scene: Node, label_prefix: String) -> void:
	var players_layer: Node2D = match_scene.get_node("PlayersLayer") as Node2D
	var children: Array[Node] = players_layer.get_children()
	_check(children.size() == 22, "%s: Exactly 22 players spawned in PlayersLayer (got %d)" % [label_prefix, children.size()])

	var home_c: int = 0
	var away_c: int = 0
	var home_gk: int = 0
	var away_gk: int = 0
	var sub_spawned: int = 0
	var all_in_bounds: bool = true
	var seen_ids: Dictionary = {}
	var overlap_count: int = 0
	var pts: Array[Vector2] = []

	for c in children:
		var fb: MatchFootballer = c as MatchFootballer
		if fb == null:
			continue
		if fb.is_substitute:
			sub_spawned += 1
		if fb.team_id == 0:
			home_c += 1
			if fb.is_goalkeeper:
				home_gk += 1
		else:
			away_c += 1
			if fb.is_goalkeeper:
				away_gk += 1
		if not PitchGeometry.is_within_pitch(fb.global_position):
			all_in_bounds = false
		seen_ids[fb.player_id] = true
		for prev in pts:
			if fb.global_position.distance_to(prev) < 28.0:
				overlap_count += 1
		pts.append(fb.global_position)

	_check(home_c == 11 and away_c == 11, "%s: 11 Home and 11 Away players active" % label_prefix)
	_check(home_gk == 1 and away_gk == 1, "%s: Exactly 1 Home GK and 1 Away GK active" % label_prefix)
	_check(sub_spawned == 0, "%s: 0 substitute players spawned onto pitch" % label_prefix)
	_check(all_in_bounds, "%s: All 22 players occupy valid pitch coordinates" % label_prefix)
	_check(seen_ids.size() == 22, "%s: All 22 spawned entities have unique player_ids" % label_prefix)
	_check(overlap_count == 0, "%s: Zero overlapping initial kickoff positions" % label_prefix)


func _run_suite() -> void:
	SaveManager.delete_save()
	CareerManager.start_new_career("Arka Kusuma", 16, "Indonesia", "ST", "Right")
	_check(GameManager.go_to_match(), "Navigate to 11v11 FootballMatch")
	await _wait_frames(6)

	var match_scene: Node = get_tree().current_scene
	_check(match_scene != null and match_scene.name == "FootballMatch", "FootballMatch scene active")
	var cam: MatchCamera = match_scene.call("get_camera") as MatchCamera
	var minimap: TacticalMinimap = match_scene.call("get_minimap") as TacticalMinimap
	var ball: MatchBall = match_scene.get_node("MatchBall") as MatchBall
	var banner: PanelContainer = match_scene.get_node("HUDLayer/HUDRoot/BannerCenter/BannerPanel") as PanelContainer
	var touch_controls: Control = match_scene.get_node("HUDLayer/HUDRoot/TouchControls") as Control

	# Hide kickoff banner briefly for crystal-clear formation inspection screenshots
	banner.visible = false

	# 1. Formation 4-3-3 Kickoff
	_check(bool(match_scene.call("apply_formations", "4-3-3", "4-3-3")), "Apply 4-3-3 vs 4-3-3")
	cam.set_mode(MatchCamera.CameraMode.WIDE, true)
	await _wait_frames(3)
	_validate_22_spawned(match_scene, "4-3-3")
	await _snap("01_kickoff_433.png")

	# 2. Formation 4-4-2 Kickoff
	_check(bool(match_scene.call("apply_formations", "4-4-2", "4-4-2")), "Apply 4-4-2 vs 4-4-2")
	cam.set_mode(MatchCamera.CameraMode.WIDE, true)
	await _wait_frames(3)
	_validate_22_spawned(match_scene, "4-4-2")
	await _snap("02_kickoff_442.png")

	# 3. Formation 4-2-3-1 Kickoff
	_check(bool(match_scene.call("apply_formations", "4-2-3-1", "4-2-3-1")), "Apply 4-2-3-1 vs 4-2-3-1")
	cam.set_mode(MatchCamera.CameraMode.WIDE, true)
	await _wait_frames(3)
	_validate_22_spawned(match_scene, "4-2-3-1")
	await _snap("03_kickoff_4231.png")

	# Switch back to default 4-3-3 vs 4-4-2 for live gameplay checks
	match_scene.call("apply_formations", "4-3-3", "4-4-2")
	match_scene.set("_phase_timer", 0.01)
	await _wait_physics(4)
	_check(MatchManager.state == MatchManager.MatchState.PLAYING, "11v11 match transitions cleanly to PLAYING")

	# 4. Camera Standard View & Follow & Bounds
	cam.set_mode(MatchCamera.CameraMode.STANDARD, true)
	await _wait_frames(3)
	_check(cam.is_within_world_bounds(), "Standard camera stays strictly within WORLD_RECT bounds")
	var cam_before: Vector2 = cam.global_position
	var match_input: MatchInput = match_scene.get_node("MatchInput") as MatchInput
	match_input.set_virtual_move(Vector2(1.0, -0.35))
	match_input.set_virtual_sprint(true)
	await _wait_physics(25)
	match_input.set_virtual_move(Vector2.ZERO)
	match_input.set_virtual_sprint(false)
	await _wait_frames(6)
	_check(cam.global_position.distance_to(cam_before) > 10.0, "Standard camera smoothly follows user/ball action (moved %.1f px)" % cam.global_position.distance_to(cam_before))
	_check(cam.is_within_world_bounds(), "Standard camera stays inside WORLD_RECT after movement")
	await _snap("04_camera_standard.png")

	# Edge clamp stress test (ball at extreme corner)
	ball.release_owner()
	ball.global_position = PitchGeometry.CORNER_TOP_LEFT
	cam.snap_to_focus()
	_check(cam.is_within_world_bounds(), "Camera clamps strictly inside WORLD_RECT at top-left corner")

	# 5. Camera Wide View
	cam.set_mode(MatchCamera.CameraMode.WIDE, true)
	await _wait_frames(4)
	_check(cam.is_within_world_bounds(), "Wide camera stays strictly within WORLD_RECT bounds")
	await _snap("05_camera_wide.png")

	# 6. Minimap Verification + Touch Controls Layout
	_check(minimap.get_mapped_player_count() == 22, "TacticalMinimap represents all 22 active players")
	_check(minimap.has_user_indicator(), "TacticalMinimap highlights user-controlled player")
	var mapped_ball: Vector2 = minimap.map_world_to_minimap(ball.global_position)
	_check(minimap.get_inner_pitch_rect().grow(1.0).has_point(mapped_ball), "TacticalMinimap maps ball inside inner pitch rect")
	cam.set_mode(MatchCamera.CameraMode.STANDARD, true)
	touch_controls.visible = true
	await _snap("06_minimap_and_touch.png")
	touch_controls.visible = false

	# 7. Live 22-player gameplay & HUD screenshot + Performance measurement (120 frames)
	ball.reset_to_center()
	ball.is_active = true
	cam.set_mode(MatchCamera.CameraMode.WIDE, true)
	var start_usec: int = Time.get_ticks_usec()
	var phys_sum: float = 0.0
	var phys_max: float = 0.0
	var max_mem: float = 0.0
	var max_nodes: float = 0.0
	for _s in range(120):
		await get_tree().process_frame
		var pm: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		phys_sum += pm
		phys_max = maxf(phys_max, pm)
		max_mem = maxf(max_mem, Performance.get_monitor(Performance.MEMORY_STATIC))
		max_nodes = maxf(max_nodes, Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var elapsed_s: float = float(Time.get_ticks_usec() - start_usec) / 1000000.0
	var wall_fps: float = 120.0 / maxf(0.001, elapsed_s)
	var avg_phys: float = phys_sum / 120.0
	print("=== PHASE 1 11v11 (22 PLAYERS) PERFORMANCE ===")
	print("Wall FPS (120 frames in %.2fs): %.1f FPS" % [elapsed_s, wall_fps])
	print("Physics frame time: avg=%.3f ms, max=%.3f ms" % [avg_phys, phys_max])
	print("Static Memory peak: %.2f MB | Peak Nodes: %d | Orphans: %d" % [
		max_mem / (1024.0 * 1024.0),
		int(max_nodes),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	])
	await _snap("07_match_hud_22_players.png")
