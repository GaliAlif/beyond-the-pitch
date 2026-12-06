extends Node

## Phase 11 Live OpenGL Performance & Long-Session Stability Regression Suite.
## Asserts real runtime performance budgets, AI/GK cadence bounds, baked crowd render
## object ceilings, dirty-flagged HUD/presentation costs, and zero memory/orphan leaks
## across multi-scene reload cycles.

const TEMP_SAVE_PATH: String = "user://phase11_regression_save.json"

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	call_deferred("_detach_and_run")


func _detach_and_run() -> void:
	var tree: SceneTree = get_tree()
	var root: Window = tree.root
	if tree.current_scene == self:
		tree.current_scene = null
	if get_parent() != root:
		get_parent().remove_child(self)
		root.add_child(self)
	await _run_suite()


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % msg)


func _run_suite() -> void:
	print("=== PHASE 11 LIVE PERFORMANCE REGRESSION SUITE ===")
	AudioManager.set_muted(true)
	CareerManager.start_new_career("Bima Pratama", 17, "Indonesia", "ST", "Right")

	# 1. Main Menu & Career Dashboard sanity + 0 orphans
	get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")
	await _wait_frames(10)
	_assert_true(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Main Menu has 0 orphan nodes")

	get_tree().change_scene_to_file("res://scenes/career/career_dashboard.tscn")
	await _wait_frames(10)
	_assert_true(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Career Dashboard has 0 orphan nodes")

	# 2. Live 11v11 Match Performance & Optimization Budgets (240 physics frames + 120 render frames)
	get_tree().change_scene_to_file("res://scenes/match/football_match.tscn")
	await _wait_frames(10)
	var match_scene: Node = get_tree().current_scene
	_force_live(match_scene)
	await _wait_frames(5)

	_assert_true(int(match_scene.call("get_active_player_count")) == 22, "Full 11v11 match has 22 active footballers")
	_assert_true(PlayerSpriteAnimator.get_cached_texture_count() <= 5, "Shared sprite sheet cache bounded (<= 5 sheets)")

	var ai_ctrl: MatchAIController = match_scene.get_node("MatchAIController") as MatchAIController
	var ball: MatchBall = match_scene.get_node("MatchBall") as MatchBall
	var action_sys: FootballActionSystem = match_scene.get("_action_system") as FootballActionSystem

	var gk_cnt_0: int = ai_ctrl.gk_update_count
	var ai_us_sum: float = 0.0
	var ball_us_sum: float = 0.0
	var act_us_sum: float = 0.0
	var ref_us_sum: float = 0.0
	var pres_us_sum: float = 0.0
	var hud_us_sum: float = 0.0
	var obj_sum: float = 0.0

	const SIM_FRAMES: int = 240
	for _i in range(SIM_FRAMES):
		await get_tree().physics_frame
		ai_us_sum += float(ai_ctrl.last_step_usec)
		ball_us_sum += float(ball.get_last_physics_usec())
		act_us_sum += float(action_sys.last_step_usec)
		ref_us_sum += float(match_scene.call("get_last_referee_usec"))
		pres_us_sum += float(match_scene.call("get_last_presentation_usec"))
		obj_sum += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		var th0: int = Time.get_ticks_usec()
		match_scene.call("_update_live_player_hud")
		hud_us_sum += float(Time.get_ticks_usec() - th0)

	var gk_updates: int = ai_ctrl.gk_update_count - gk_cnt_0
	var ai_avg: float = ai_us_sum / float(SIM_FRAMES)
	var ball_avg: float = ball_us_sum / float(SIM_FRAMES)
	var act_avg: float = act_us_sum / float(SIM_FRAMES)
	var ref_avg: float = ref_us_sum / float(SIM_FRAMES)
	var pres_avg: float = pres_us_sum / float(SIM_FRAMES)
	var hud_avg: float = hud_us_sum / float(SIM_FRAMES)
	var objs_avg: float = obj_sum / float(SIM_FRAMES)

	# Measure live render FPS over 120 uncapped frames (disable VSync strictly during uncapped throughput sample
	# so host DWM/battery VSync caps do not mask actual engine rendering performance, then restore)
	var prev_vsync: DisplayServer.VSyncMode = DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await get_tree().process_frame
	var t_r0: int = Time.get_ticks_usec()
	for _r in range(120):
		await get_tree().process_frame
	var render_elapsed_s: float = maxf(0.001, float(Time.get_ticks_usec() - t_r0) / 1000000.0)
	var render_fps: float = 120.0 / render_elapsed_s
	DisplayServer.window_set_vsync_mode(prev_vsync)

	_assert_true(render_fps >= 60.0, "Live 11v11 render FPS must exceed 60 FPS target (got %.1f)" % render_fps)
	_assert_true(objs_avg <= 600.0, "Baked PitchRenderer keeps match render objects <= 600 (got %.1f)" % objs_avg)
	_assert_true(gk_updates <= 260, "GK AI cadence stays bounded near 20 Hz/GK over 4s (got %d updates)" % gk_updates)
	_assert_true(ai_avg <= 4500.0, "MatchAIController avg stays well within frame budget (got %.1f us)" % ai_avg)
	_assert_true(ball_avg <= 200.0, "BallPhysicsComponent avg <= 200 us (got %.1f us)" % ball_avg)
	_assert_true(act_avg <= 350.0, "FootballActionSystem avg <= 350 us (got %.1f us)" % act_avg)
	_assert_true(ref_avg <= 150.0, "Referee+Offside avg <= 150 us (got %.1f us)" % ref_avg)
	_assert_true(pres_avg <= 150.0, "Dirty-flagged MatchPresentation+Referee avg <= 150 us (got %.1f us)" % pres_avg)
	_assert_true(hud_avg <= 150.0, "Dirty-flagged HUD update avg <= 150 us (got %.1f us)" % hud_avg)
	_assert_true(int(Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS)) == 22, "Physics2D active objects == 22 footballers")
	_assert_true(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Live match has 0 orphan nodes")

	# 3. Save/Load & Career Sync budgets
	SaveManager.delete_save(TEMP_SAVE_PATH)
	var t_sv0: int = Time.get_ticks_usec()
	var sv_res: Dictionary = SaveManager.save_career(CareerManager.player, TEMP_SAVE_PATH)
	var sv_ms: float = float(Time.get_ticks_usec() - t_sv0) / 1000.0
	var ld_res: Dictionary = SaveManager.load_career(TEMP_SAVE_PATH)
	var t_sm0: int = Time.get_ticks_usec()
	var sm_res: Dictionary = SaveManager.get_save_summary(TEMP_SAVE_PATH)
	var sm_ms: float = float(Time.get_ticks_usec() - t_sm0) / 1000.0
	SaveManager.delete_save(TEMP_SAVE_PATH)

	_assert_true(bool(sv_res.get("ok", false)) and bool(ld_res.get("ok", false)) and bool(sm_res.get("exists", false)),
		"Save/Load/Summary all succeed")
	_assert_true(sv_ms < 50.0, "SaveManager save completes cleanly under 50 ms (got %.2f ms)" % sv_ms)
	_assert_true(sm_ms < 25.0, "SaveManager summary read completes cleanly under 25 ms (got %.2f ms)" % sm_ms)

	# 4. Multi-cycle Scene Reload Stability (leak & orphan node guard)
	var mem_c1: float = 0.0
	var nodes_c1: int = 0
	var objs_c1: int = 0
	var mem_c2: float = 0.0
	var nodes_c2: int = 0
	var objs_c2: int = 0

	for cycle in range(2):
		get_tree().change_scene_to_file("res://scenes/career/career_dashboard.tscn")
		await _wait_frames(8)
		get_tree().change_scene_to_file("res://scenes/match/football_match.tscn")
		await _wait_frames(8)
		_force_live(get_tree().current_scene)
		for _f in range(90):
			await get_tree().physics_frame
		if cycle == 0:
			mem_c1 = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
			nodes_c1 = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			objs_c1 = int(Performance.get_monitor(Performance.OBJECT_COUNT))
		else:
			mem_c2 = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
			nodes_c2 = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			objs_c2 = int(Performance.get_monitor(Performance.OBJECT_COUNT))

	var mem_growth: float = absf(mem_c2 - mem_c1)
	var node_delta: int = absi(nodes_c2 - nodes_c1)
	var obj_delta: int = absi(objs_c2 - objs_c1)
	var final_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	_assert_true(mem_growth <= 1.0, "Static RAM stable across match reloads (delta=%.2f MB)" % mem_growth)
	_assert_true(node_delta == 0, "Node count identical across match reloads (delta=%d)" % node_delta)
	_assert_true(obj_delta <= 20, "ObjectDB count stable across match reloads (delta=%d)" % obj_delta)
	_assert_true(final_orphans == 0, "Zero orphan nodes after repeated match reloads")

	print("PHASE 11 LIVE PERF METRICS: render_fps=%.1f objs=%.1f AI=%.0fus GK_upd=%d Pres=%.0fus HUD=%.0fus mem_delta=%.2fMB orphans=%d" % [
		render_fps, objs_avg, ai_avg, gk_updates, pres_avg, hud_avg, mem_growth, final_orphans
	])
	print("PHASE 11 LIVE PERF RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _force_live(match_scene: Node) -> void:
	if match_scene == null:
		return
	match_scene.set("_phase_timer", 0.0)
	var bp: Control = match_scene.get_node_or_null("HUDLayer/HUDRoot/BannerCenter/BannerPanel") as Control
	if bp != null:
		bp.visible = false
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	var rules: Variant = match_scene.call("get_rules_system")
	if rules != null:
		rules.call("transition_to", MatchRulesSystem.FlowState.LIVE, "perf_reg")
	var b: MatchBall = match_scene.get_node_or_null("MatchBall") as MatchBall
	if b != null:
		b.is_active = true
		b.is_goal_scored = false


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame
