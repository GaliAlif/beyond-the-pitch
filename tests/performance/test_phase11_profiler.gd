extends Node

## Phase 11 Comprehensive Performance Profiler (Scenarios A–H).
## Measures Rendering, Physics, AI, Animation/Presentation, Career Sync, Save/Load,
## and Long-Session Memory/Stability across the live OpenGL runtime.
## Detaches onto get_tree().root so scene transitions never free the harness.

const OUTPUT_DIR: String = "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/scratch"
const TEMP_SAVE_PATH: String = "user://phase11_perf_test_save.json"

var _report: Dictionary = {}
var _run_label: String = "baseline"


func _ready() -> void:
	var env_lbl: String = OS.get_environment("BTP_PROF_LABEL")
	if not env_lbl.is_empty():
		_run_label = env_lbl
	call_deferred("_detach_and_run")


func _detach_and_run() -> void:
	var tree: SceneTree = get_tree()
	var root: Window = tree.root
	if tree.current_scene == self:
		tree.current_scene = null
	if get_parent() != root:
		get_parent().remove_child(self)
		root.add_child(self)
	await _run_all_scenarios()


func _run_all_scenarios() -> void:
	print("=== PHASE 11 PERFORMANCE PROFILER [%s] ===" % _run_label.to_upper())
	AudioManager.set_muted(true)

	_report = {
		"label": _run_label,
		"timestamp_unix": Time.get_unix_time_from_system(),
		"godot_version": Engine.get_version_info().get("string", "4.4.1"),
		"renderer": RenderingServer.get_video_adapter_name(),
		"scenarios": {}
	}

	# A. Main Menu Idle
	_report["scenarios"]["A_main_menu_idle"] = await _scenario_a_main_menu()
	# B. Career Dashboard
	_report["scenarios"]["B_career_dashboard"] = await _scenario_b_career_dashboard()
	# C. Match Initialization
	_report["scenarios"]["C_match_init"] = await _scenario_c_match_init()
	# D. Full 11v11 Match (360 frames = 6s live sim)
	_report["scenarios"]["D_full_11v11_match"] = await _scenario_d_full_match()
	# E. High-Intensity Gameplay (sprint, dribble, pass, shoot, tackle, GK dive, switch, celebration)
	_report["scenarios"]["E_high_intensity"] = await _scenario_e_high_intensity()
	# F. Match Summary & Career Sync
	_report["scenarios"]["F_match_summary_career_sync"] = await _scenario_f_summary_and_sync()
	# G. Save & Load
	_report["scenarios"]["G_save_and_load"] = await _scenario_g_save_load()
	# H. Long-Session Simulation (900 frames + 3 full match scene reloads)
	_report["scenarios"]["H_long_session"] = await _scenario_h_long_session()

	_write_json_report()
	_print_summary()
	SaveManager.delete_save(TEMP_SAVE_PATH)
	get_tree().quit(0)


# ==============================================================================
# SCENARIO A — MAIN MENU IDLE
# ==============================================================================

func _scenario_a_main_menu() -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")
	await _wait_frames(15)
	var load_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var stats: Dictionary = await _sample_frames(120, false)
	stats["scene_transition_ms"] = snappedf(load_ms, 0.01)
	print("[A] Main Menu Idle: fps=%.1f frame_avg=%.2fms p95=%.2fms draw_calls=%.0f mem=%.2fMB orphans=%d" % [
		stats["fps_avg"], stats["frame_ms_avg"], stats["frame_ms_p95"], stats["draw_calls_avg"], stats["mem_static_mb"], stats["orphan_nodes"]
	])
	return stats


# ==============================================================================
# SCENARIO B — CAREER DASHBOARD
# ==============================================================================

func _scenario_b_career_dashboard() -> Dictionary:
	CareerManager.start_new_career("Bima Pratama", 17, "Indonesia", "ST", "Right")
	var t0: int = Time.get_ticks_usec()
	get_tree().change_scene_to_file("res://scenes/career/career_dashboard.tscn")
	await _wait_frames(15)
	var load_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var stats: Dictionary = await _sample_frames(120, false)
	stats["scene_transition_ms"] = snappedf(load_ms, 0.01)
	print("[B] Career Dashboard: fps=%.1f frame_avg=%.2fms p95=%.2fms draw_calls=%.0f mem=%.2fMB orphans=%d" % [
		stats["fps_avg"], stats["frame_ms_avg"], stats["frame_ms_p95"], stats["draw_calls_avg"], stats["mem_static_mb"], stats["orphan_nodes"]
	])
	return stats


# ==============================================================================
# SCENARIO C — MATCH INITIALIZATION
# ==============================================================================

func _scenario_c_match_init() -> Dictionary:
	var mem_before: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	var nodes_before: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))

	var t0: int = Time.get_ticks_usec()
	get_tree().change_scene_to_file("res://scenes/match/football_match.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var cold_init_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0

	# Measure warm re-spawn of formations (22 players)
	var match_scene: Node = get_tree().current_scene
	var t_respawn_0: int = Time.get_ticks_usec()
	if match_scene != null and match_scene.has_method("apply_formations"):
		match_scene.call("apply_formations", "4-3-3", "4-4-2")
	var respawn_ms: float = float(Time.get_ticks_usec() - t_respawn_0) / 1000.0

	await _wait_frames(5)
	var mem_after: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	var nodes_after: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))

	var out: Dictionary = {
		"cold_scene_init_ms": snappedf(cold_init_ms, 0.01),
		"warm_22p_respawn_ms": snappedf(respawn_ms, 0.01),
		"mem_static_mb": snappedf(mem_after / 1048576.0, 0.01),
		"mem_delta_mb": snappedf((mem_after - mem_before) / 1048576.0, 0.01),
		"node_count": nodes_after,
		"node_delta": nodes_after - nodes_before,
		"shared_sheet_cache_count": PlayerSpriteAnimator.get_cached_texture_count(),
		"active_players": int(match_scene.call("get_active_player_count")) if (match_scene != null and match_scene.has_method("get_active_player_count")) else 0,
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	}
	print("[C] Match Init: cold=%.2fms respawn22=%.2fms mem=%.2fMB (delta %.2fMB) nodes=%d sheets=%d" % [
		out["cold_scene_init_ms"], out["warm_22p_respawn_ms"], out["mem_static_mb"], out["mem_delta_mb"], out["node_count"], out["shared_sheet_cache_count"]
	])
	return out


# ==============================================================================
# SCENARIO D — FULL 11v11 MATCH (360 LIVE PHYSICS FRAMES)
# ==============================================================================

func _scenario_d_full_match() -> Dictionary:
	var match_scene: Node = get_tree().current_scene
	_force_match_live(match_scene)
	await _wait_frames(10)

	var stats: Dictionary = await _sample_match_frames(match_scene, 360, false)
	print("[D] Full 11v11 Match: render_fps=%.1f (%.2fms p95=%.2fms) phys_avg=%.2fms draw=%.0f objs=%.0f | AI=%.0fus TeamA=%.0fus IndivB=%.0fus GK=%.0fus Mov22=%.0fus Ball=%.0fus Act=%.0fus Ref=%.0fus Ctrl=%.0fus Pres=%.0fus HUD=%.0fus" % [
		stats["render_fps_avg"], stats["render_frame_ms_avg"], stats["render_frame_ms_p95"], stats["physics_ms_avg"], stats["draw_calls_avg"], stats["render_objects_avg"],
		stats["ai_total_usec_avg"], stats["team_ai_usec_avg"], stats["indiv_ai_usec_avg"], stats["gk_ai_usec_avg"],
		stats["move22_usec_avg"], stats["ball_phys_usec_avg"], stats["actions_usec_avg"],
		stats["referee_usec_avg"], stats["control_usec_avg"], stats["presentation_usec_avg"], stats["hud_update_usec_avg"]
	])
	return stats


# ==============================================================================
# SCENARIO E — HIGH-INTENSITY GAMEPLAY
# ==============================================================================

func _scenario_e_high_intensity() -> Dictionary:
	var match_scene: Node = get_tree().current_scene
	_force_match_live(match_scene)
	var stats: Dictionary = await _sample_match_frames(match_scene, 240, true)
	print("[E] High-Intensity: render_fps=%.1f (%.2fms p95=%.2fms) phys_avg=%.2fms draw=%.0f objs=%.0f | AI=%.0fus GK=%.0fus Mov22=%.0fus Ball=%.0fus Act=%.0fus Pres=%.0fus HUD=%.0fus" % [
		stats["render_fps_avg"], stats["render_frame_ms_avg"], stats["render_frame_ms_p95"], stats["physics_ms_avg"], stats["draw_calls_avg"], stats["render_objects_avg"],
		stats["ai_total_usec_avg"], stats["gk_ai_usec_avg"], stats["move22_usec_avg"], stats["ball_phys_usec_avg"], stats["actions_usec_avg"], stats["presentation_usec_avg"], stats["hud_update_usec_avg"]
	])
	return stats


# ==============================================================================
# SCENARIO F — MATCH SUMMARY & CAREER SYNCHRONIZATION
# ==============================================================================

func _scenario_f_summary_and_sync() -> Dictionary:
	# Ensure active stats have realistic career pro contributions
	var stats_obj: MatchStats = MatchManager.current_stats
	if stats_obj != null:
		stats_obj.player_team_score = 3
		stats_obj.opponent_team_score = 1
		stats_obj.goals = 2
		stats_obj.assists = 1
		stats_obj.shots = 5
		stats_obj.shots_on_target = 4
		stats_obj.passes = 28
		stats_obj.successful_passes = 24
		stats_obj.tackles = 3
		stats_obj.interceptions = 2
		stats_obj.started_match = true

	var sync_times_usec: Array[float] = []
	var rating_times_usec: Array[float] = []
	var dev_times_usec: Array[float] = []
	var prog_times_usec: Array[float] = []

	# Benchmark pure career sync subsystems (10 iterations on cloned PlayerData so real career stays clean)
	var club_dict: Dictionary = CareerManager.get_current_club()
	for iter in range(10):
		var clone_p: PlayerData = PlayerData.from_dict(CareerManager.player.to_dict())
		var st_copy: MatchStats = MatchStats.new()
		st_copy.match_id = "perf_sync_test_%d" % iter
		st_copy.player_team_score = 3
		st_copy.opponent_team_score = 1
		st_copy.goals = 2
		st_copy.assists = 1
		st_copy.shots = 5
		st_copy.shots_on_target = 4
		st_copy.passes = 28
		st_copy.successful_passes = 24
		st_copy.tackles = 3
		st_copy.interceptions = 2
		st_copy.minutes_played = 90
		st_copy.started_match = true

		var t_r0: int = Time.get_ticks_usec()
		var r_res: Dictionary = MatchRatingSystem.evaluate(st_copy, clone_p.position)
		rating_times_usec.append(float(Time.get_ticks_usec() - t_r0))
		st_copy.match_rating = float(r_res.get("final_rating", 7.0))

		var t_d0: int = Time.get_ticks_usec()
		var _d_res: Dictionary = PlayerDevelopmentSystem.evaluate_match_development(clone_p, st_copy, int(club_dict.get("weekly_wage", 150)))
		dev_times_usec.append(float(Time.get_ticks_usec() - t_d0))

		var t_p0: int = Time.get_ticks_usec()
		var _p_res: Dictionary = CareerProgressionSystem.apply_post_match_progression(clone_p, st_copy, club_dict)
		prog_times_usec.append(float(Time.get_ticks_usec() - t_p0))

		var clone_p2: PlayerData = PlayerData.from_dict(CareerManager.player.to_dict())
		var st_copy2: MatchStats = MatchStats.new()
		st_copy2.match_id = "perf_full_sync_%d" % iter
		st_copy2.player_team_score = 3
		st_copy2.opponent_team_score = 1
		st_copy2.goals = 2
		st_copy2.assists = 1
		st_copy2.shots = 5
		st_copy2.shots_on_target = 4
		st_copy2.passes = 28
		st_copy2.successful_passes = 24
		st_copy2.tackles = 3
		st_copy2.interceptions = 2
		st_copy2.minutes_played = 90
		st_copy2.started_match = true

		var t_s0: int = Time.get_ticks_usec()
		var _full: Dictionary = CareerMatchSync.sync_match_to_career(clone_p2, st_copy2, club_dict)
		sync_times_usec.append(float(Time.get_ticks_usec() - t_s0))

	# Finish match & measure live transition into MatchSummary UI
	var t_trans0: int = Time.get_ticks_usec()
	MatchManager.finish_match()
	get_tree().change_scene_to_file("res://scenes/match/match_summary.tscn")
	await _wait_frames(15)
	var trans_ms: float = float(Time.get_ticks_usec() - t_trans0) / 1000.0
	var ui_stats: Dictionary = await _sample_frames(60, false)

	var out: Dictionary = {
		"career_sync_usec_avg": snappedf(_avg(sync_times_usec), 0.1),
		"career_sync_usec_max": snappedf(_max(sync_times_usec), 0.1),
		"rating_usec_avg": snappedf(_avg(rating_times_usec), 0.1),
		"development_usec_avg": snappedf(_avg(dev_times_usec), 0.1),
		"progression_usec_avg": snappedf(_avg(prog_times_usec), 0.1),
		"summary_transition_ms": snappedf(trans_ms, 0.01),
		"summary_fps_avg": ui_stats["fps_avg"],
		"summary_frame_ms_avg": ui_stats["frame_ms_avg"],
		"summary_draw_calls_avg": ui_stats["draw_calls_avg"],
		"mem_static_mb": ui_stats["mem_static_mb"],
		"orphan_nodes": ui_stats["orphan_nodes"]
	}
	print("[F] Summary & Career Sync: sync=%.1fus (rating=%.1f dev=%.1f prog=%.1f) trans=%.2fms summary_fps=%.1f" % [
		out["career_sync_usec_avg"], out["rating_usec_avg"], out["development_usec_avg"], out["progression_usec_avg"],
		out["summary_transition_ms"], out["summary_fps_avg"]
	])
	return out


# ==============================================================================
# SCENARIO G — SAVE & LOAD
# ==============================================================================

func _scenario_g_save_load() -> Dictionary:
	SaveManager.delete_save(TEMP_SAVE_PATH)
	var p: PlayerData = CareerManager.player

	# Populate realistic rich career history (20 matches, milestones, news)
	for m in range(20):
		p.record_applied_match("bench_match_%d" % m)
		p.add_news("Match %d Report" % (m + 1), "Strong 7.6 display with 1 goal and 1 assist against Club %d." % m, "Match")

	var t_c0: int = Time.get_ticks_usec()
	var save_cold: Dictionary = SaveManager.save_career(p, TEMP_SAVE_PATH)
	var cold_save_ms: float = float(Time.get_ticks_usec() - t_c0) / 1000.0

	var t_cl0: int = Time.get_ticks_usec()
	var load_cold: Dictionary = SaveManager.load_career(TEMP_SAVE_PATH)
	var cold_load_ms: float = float(Time.get_ticks_usec() - t_cl0) / 1000.0

	var warm_save_ms_arr: Array[float] = []
	var warm_load_ms_arr: Array[float] = []
	var summary_ms_arr: Array[float] = []
	var to_dict_usec_arr: Array[float] = []
	var from_dict_usec_arr: Array[float] = []

	for _i in range(10):
		var td0: int = Time.get_ticks_usec()
		var d: Dictionary = p.to_dict()
		to_dict_usec_arr.append(float(Time.get_ticks_usec() - td0))

		var fd0: int = Time.get_ticks_usec()
		var _p2: PlayerData = PlayerData.from_dict(d)
		from_dict_usec_arr.append(float(Time.get_ticks_usec() - fd0))

		var ts0: int = Time.get_ticks_usec()
		SaveManager.save_career(p, TEMP_SAVE_PATH)
		warm_save_ms_arr.append(float(Time.get_ticks_usec() - ts0) / 1000.0)

		var tl0: int = Time.get_ticks_usec()
		SaveManager.load_career(TEMP_SAVE_PATH)
		warm_load_ms_arr.append(float(Time.get_ticks_usec() - tl0) / 1000.0)

		var tsm0: int = Time.get_ticks_usec()
		SaveManager.get_save_summary(TEMP_SAVE_PATH)
		summary_ms_arr.append(float(Time.get_ticks_usec() - tsm0) / 1000.0)

	var save_bytes: int = FileAccess.get_file_as_bytes(TEMP_SAVE_PATH).size()

	var out: Dictionary = {
		"save_ok": bool(save_cold.get("ok", false)),
		"load_ok": bool(load_cold.get("ok", false)),
		"save_file_bytes": save_bytes,
		"cold_save_ms": snappedf(cold_save_ms, 0.01),
		"cold_load_ms": snappedf(cold_load_ms, 0.01),
		"warm_save_ms_avg": snappedf(_avg(warm_save_ms_arr), 0.01),
		"warm_save_ms_max": snappedf(_max(warm_save_ms_arr), 0.01),
		"warm_load_ms_avg": snappedf(_avg(warm_load_ms_arr), 0.01),
		"warm_load_ms_max": snappedf(_max(warm_load_ms_arr), 0.01),
		"summary_read_ms_avg": snappedf(_avg(summary_ms_arr), 0.01),
		"to_dict_usec_avg": snappedf(_avg(to_dict_usec_arr), 0.1),
		"from_dict_usec_avg": snappedf(_avg(from_dict_usec_arr), 0.1)
	}
	print("[G] Save & Load (%d B): cold_save=%.2fms warm_save=%.2fms cold_load=%.2fms warm_load=%.2fms to_dict=%.0fus from_dict=%.0fus" % [
		save_bytes, out["cold_save_ms"], out["warm_save_ms_avg"], out["cold_load_ms"], out["warm_load_ms_avg"],
		out["to_dict_usec_avg"], out["from_dict_usec_avg"]
	])
	return out


# ==============================================================================
# SCENARIO H — LONG-SESSION SIMULATION & LEAK DETECTION
# ==============================================================================

func _scenario_h_long_session() -> Dictionary:
	var checkpoints: Array[Dictionary] = []

	for cycle in range(3):
		get_tree().change_scene_to_file("res://scenes/career/career_dashboard.tscn")
		await _wait_frames(10)
		get_tree().change_scene_to_file("res://scenes/match/football_match.tscn")
		await _wait_frames(10)
		var match_scene: Node = get_tree().current_scene
		_force_match_live(match_scene)

		var seg: Dictionary = await _sample_match_frames(match_scene, 300, false)
		checkpoints.append({
			"cycle": cycle + 1,
			"frame_ms_avg": seg["frame_ms_avg"],
			"frame_ms_p95": seg["frame_ms_p95"],
			"ai_total_usec_avg": seg["ai_total_usec_avg"],
			"mem_static_mb": seg["mem_static_mb"],
			"mem_peak_mb": seg["mem_peak_mb"],
			"texture_mem_kb": seg["texture_mem_kb"],
			"object_count": seg["object_count"],
			"node_count": seg["node_count"],
			"orphan_nodes": seg["orphan_nodes"]
		})

	var c0: Dictionary = checkpoints[0]
	var c_last: Dictionary = checkpoints[checkpoints.size() - 1]
	var mem_growth_mb: float = float(c_last["mem_static_mb"]) - float(c0["mem_static_mb"])
	var obj_growth: int = int(c_last["object_count"]) - int(c0["object_count"])
	var node_growth: int = int(c_last["node_count"]) - int(c0["node_count"])

	var out: Dictionary = {
		"total_live_frames": 900,
		"scene_reload_cycles": 3,
		"checkpoints": checkpoints,
		"mem_growth_mb_c1_to_c3": snappedf(mem_growth_mb, 0.02),
		"object_growth_c1_to_c3": obj_growth,
		"node_growth_c1_to_c3": node_growth,
		"final_orphan_nodes": int(c_last["orphan_nodes"]),
		"frame_ms_drift": snappedf(float(c_last["frame_ms_avg"]) - float(c0["frame_ms_avg"]), 0.02)
	}
	print("[H] Long-Session (900f, 3 reloads): mem_growth=%.2fMB obj_delta=%d node_delta=%d orphans=%d frame_drift=%.2fms" % [
		out["mem_growth_mb_c1_to_c3"], out["object_growth_c1_to_c3"], out["node_growth_c1_to_c3"],
		out["final_orphan_nodes"], out["frame_ms_drift"]
	])
	return out


# ==============================================================================
# SAMPLING HELPERS
# ==============================================================================

func _force_match_live(match_scene: Node) -> void:
	if match_scene == null:
		return
	match_scene.set("_phase_timer", 0.0)
	var bp: Control = match_scene.get_node_or_null("HUDLayer/HUDRoot/BannerCenter/BannerPanel") as Control
	if bp != null:
		bp.visible = false
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	var rules: Variant = match_scene.call("get_rules_system")
	if rules != null:
		rules.call("transition_to", MatchRulesSystem.FlowState.LIVE, "perf_test")
	var ball: MatchBall = match_scene.get_node_or_null("MatchBall") as MatchBall
	if ball != null:
		ball.is_active = true
		ball.is_goal_scored = false


func _sample_frames(frame_count: int, _is_match: bool) -> Dictionary:
	var frame_ms: Array[float] = []
	var proc_ms: Array[float] = []
	var phys_ms: Array[float] = []
	var draw_calls: Array[float] = []
	var render_objs: Array[float] = []

	var prev_t: int = Time.get_ticks_usec()
	for _i in range(frame_count):
		await get_tree().process_frame
		var now_t: int = Time.get_ticks_usec()
		frame_ms.append(float(now_t - prev_t) / 1000.0)
		prev_t = now_t
		proc_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		phys_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		render_objs.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))

	var avg_f: float = _avg(frame_ms)
	return {
		"frames": frame_count,
		"fps_avg": snappedf(1000.0 / maxf(0.01, avg_f), 0.1),
		"frame_ms_avg": snappedf(avg_f, 0.02),
		"frame_ms_p95": snappedf(_percentile(frame_ms, 0.95), 0.02),
		"frame_ms_p99": snappedf(_percentile(frame_ms, 0.99), 0.02),
		"frame_ms_max": snappedf(_max(frame_ms), 0.02),
		"process_ms_avg": snappedf(_avg(proc_ms), 0.02),
		"physics_ms_avg": snappedf(_avg(phys_ms), 0.02),
		"draw_calls_avg": snappedf(_avg(draw_calls), 0.1),
		"render_objects_avg": snappedf(_avg(render_objs), 0.1),
		"video_mem_kb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1024.0, 0.1),
		"texture_mem_kb": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1024.0, 0.1),
		"mem_static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.02),
		"mem_peak_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0, 0.02),
		"object_count": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"node_count": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"physics_active_objects": int(Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS)),
		"physics_collision_pairs": int(Performance.get_monitor(Performance.PHYSICS_2D_COLLISION_PAIRS))
	}


func _sample_match_frames(match_scene: Node, frame_count: int, high_intensity: bool) -> Dictionary:
	var frame_ms: Array[float] = []
	var proc_ms: Array[float] = []
	var phys_ms: Array[float] = []
	var draw_calls: Array[float] = []
	var render_objs: Array[float] = []
	var coll_pairs: Array[float] = []

	var ai_total_us: Array[float] = []
	var team_ai_us: Array[float] = []
	var indiv_ai_us: Array[float] = []
	var gk_ai_us: Array[float] = []
	var move22_us: Array[float] = []
	var ball_phys_us: Array[float] = []
	var actions_us: Array[float] = []
	var referee_us: Array[float] = []
	var control_us: Array[float] = []
	var presentation_us: Array[float] = []
	var hud_update_us: Array[float] = []

	var ai_ctrl: MatchAIController = match_scene.get_node_or_null("MatchAIController") as MatchAIController
	var ball: MatchBall = match_scene.get_node_or_null("MatchBall") as MatchBall
	var match_input: MatchInput = match_scene.get_node_or_null("MatchInput") as MatchInput
	var players_layer: Node2D = match_scene.get_node_or_null("PlayersLayer") as Node2D
	var action_sys: FootballActionSystem = match_scene.get("_action_system") as FootballActionSystem

	var team_cnt_0: int = ai_ctrl.team_update_count if ai_ctrl != null else 0
	var indiv_cnt_0: int = ai_ctrl.individual_update_count if ai_ctrl != null else 0
	var gk_cnt_0: int = ai_ctrl.gk_update_count if ai_ctrl != null else 0

	var prev_t: int = Time.get_ticks_usec()
	for i in range(frame_count):
		if high_intensity and match_scene != null and match_input != null and ball != null:
			_drive_high_intensity_frame(match_scene, match_input, ball, i)

		await get_tree().physics_frame
		var now_t: int = Time.get_ticks_usec()
		frame_ms.append(float(now_t - prev_t) / 1000.0)
		prev_t = now_t

		proc_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		phys_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		render_objs.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		coll_pairs.append(Performance.get_monitor(Performance.PHYSICS_2D_COLLISION_PAIRS))

		if ai_ctrl != null:
			ai_total_us.append(float(ai_ctrl.last_step_usec))
			team_ai_us.append(float(ai_ctrl.last_team_ai_usec))
			indiv_ai_us.append(float(ai_ctrl.last_individual_ai_usec))
			gk_ai_us.append(float(ai_ctrl.last_gk_ai_usec))
		if ball != null:
			ball_phys_us.append(float(ball.get_last_physics_usec()))
		if action_sys != null:
			actions_us.append(float(action_sys.last_step_usec))
		if match_scene != null:
			referee_us.append(float(match_scene.call("get_last_referee_usec")))
			control_us.append(float(match_scene.call("get_last_control_usec")))
			presentation_us.append(float(match_scene.call("get_last_presentation_usec")))
			# Direct timing of _update_live_player_hud() to isolate HUD overhead
			var th0: int = Time.get_ticks_usec()
			match_scene.call("_update_live_player_hud")
			hud_update_us.append(float(Time.get_ticks_usec() - th0))

		if players_layer != null:
			var sum_m: int = 0
			for ch in players_layer.get_children():
				if ch is MatchFootballer:
					sum_m += (ch as MatchFootballer).get_last_movement_usec()
			move22_us.append(float(sum_m))

		# Keep match live if high-intensity scripts triggered a goal or stoppage
		if high_intensity and MatchManager.state != MatchManager.MatchState.PLAYING and i == 215:
			_force_match_live(match_scene)

	if match_input != null:
		match_input.set_virtual_move(Vector2.ZERO)
		match_input.set_virtual_sprint(false)

	# Measure true uncapped render frame time (process_frame, independent of 60Hz physics tick pacing)
	var render_frame_ms: Array[float] = []
	var prev_rf: int = Time.get_ticks_usec()
	for _r in range(180):
		await get_tree().process_frame
		var now_rf: int = Time.get_ticks_usec()
		render_frame_ms.append(float(now_rf - prev_rf) / 1000.0)
		prev_rf = now_rf
	var avg_rf: float = _avg(render_frame_ms)

	var avg_f: float = _avg(frame_ms)
	return {
		"frames": frame_count,
		"render_fps_avg": snappedf(1000.0 / maxf(0.01, avg_rf), 0.1),
		"render_frame_ms_avg": snappedf(avg_rf, 0.02),
		"render_frame_ms_p95": snappedf(_percentile(render_frame_ms, 0.95), 0.02),
		"render_frame_ms_p99": snappedf(_percentile(render_frame_ms, 0.99), 0.02),
		"render_frame_ms_max": snappedf(_max(render_frame_ms), 0.02),
		"fps_avg": snappedf(1000.0 / maxf(0.01, avg_f), 0.1),
		"frame_ms_avg": snappedf(avg_f, 0.02),
		"frame_ms_p95": snappedf(_percentile(frame_ms, 0.95), 0.02),
		"frame_ms_p99": snappedf(_percentile(frame_ms, 0.99), 0.02),
		"frame_ms_max": snappedf(_max(frame_ms), 0.02),
		"process_ms_avg": snappedf(_avg(proc_ms), 0.02),
		"physics_ms_avg": snappedf(_avg(phys_ms), 0.02),
		"physics_ms_p95": snappedf(_percentile(phys_ms, 0.95), 0.02),
		"physics_ms_max": snappedf(_max(phys_ms), 0.02),
		"draw_calls_avg": snappedf(_avg(draw_calls), 0.1),
		"render_objects_avg": snappedf(_avg(render_objs), 0.1),
		"video_mem_kb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1024.0, 0.1),
		"texture_mem_kb": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1024.0, 0.1),
		"mem_static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.02),
		"mem_peak_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0, 0.02),
		"object_count": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"node_count": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"physics_active_objects": int(Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS)),
		"physics_collision_pairs_avg": snappedf(_avg(coll_pairs), 0.1),
		"ai_total_usec_avg": snappedf(_avg(ai_total_us), 0.1),
		"ai_total_usec_p95": snappedf(_percentile(ai_total_us, 0.95), 0.1),
		"ai_total_usec_max": snappedf(_max(ai_total_us), 0.1),
		"team_ai_usec_avg": snappedf(_avg(team_ai_us), 0.1),
		"indiv_ai_usec_avg": snappedf(_avg(indiv_ai_us), 0.1),
		"gk_ai_usec_avg": snappedf(_avg(gk_ai_us), 0.1),
		"move22_usec_avg": snappedf(_avg(move22_us), 0.1),
		"ball_phys_usec_avg": snappedf(_avg(ball_phys_us), 0.1),
		"actions_usec_avg": snappedf(_avg(actions_us), 0.1),
		"referee_usec_avg": snappedf(_avg(referee_us), 0.1),
		"control_usec_avg": snappedf(_avg(control_us), 0.1),
		"presentation_usec_avg": snappedf(_avg(presentation_us), 0.1),
		"hud_update_usec_avg": snappedf(_avg(hud_update_us), 0.1),
		"team_ai_updates": (ai_ctrl.team_update_count - team_cnt_0) if ai_ctrl != null else 0,
		"indiv_ai_updates": (ai_ctrl.individual_update_count - indiv_cnt_0) if ai_ctrl != null else 0,
		"gk_ai_updates": (ai_ctrl.gk_update_count - gk_cnt_0) if ai_ctrl != null else 0
	}


func _drive_high_intensity_frame(match_scene: Node, match_input: MatchInput, ball: MatchBall, frame_idx: int) -> void:
	# Continuously drive directional movement, sprinting, passes, shots, tackles, switches, GK dives, and a celebration
	var angle: float = float(frame_idx) * 0.08
	match_input.set_virtual_move(Vector2(cos(angle), sin(angle)).normalized())
	match_input.set_virtual_sprint(frame_idx % 40 < 28)

	var user_p: MatchFootballer = match_scene.get("_user_player") as MatchFootballer
	if frame_idx == 10 and user_p != null:
		# Place ball with user near midfield & pack players nearby for dense duel/tackle activity
		ball.global_position = user_p.global_position + Vector2(12.0, 0.0)
		ball.set_owner_player(user_p, true)
	elif frame_idx == 45:
		match_input.start_virtual_pass_charge()
	elif frame_idx == 55:
		match_input.release_virtual_pass_charge()
	elif frame_idx == 85:
		match_input.trigger_virtual_switch()
	elif frame_idx == 110:
		match_input.trigger_virtual_tackle()
	elif frame_idx == 135 and user_p != null:
		# High-speed shot on Away GK to trigger GK trajectory prediction + dive + ball trail FX
		var target_goal: Vector2 = PitchGeometry.RIGHT_GOAL_CENTER + Vector2(0.0, 48.0)
		ball.release_owner()
		ball.global_position = Vector2(PitchGeometry.RIGHT_PENALTY_RECT.position.x - 40.0, PitchGeometry.CENTER_SPOT.y + 20.0)
		ball.physics.position = ball.global_position
		ball.kick((target_goal - ball.global_position).normalized(), 740.0, user_p, true, false, 95.0, Vector3(0.0, 0.5, 0.0))
	elif frame_idx == 180:
		# Trigger contextual goal celebration presentation stress
		var pres: MatchPresentationManager = match_scene.call("get_presentation_manager") as MatchPresentationManager
		var ref_a: RefereeAnimationController = match_scene.call("get_referee_animator") as RefereeAnimationController
		var all_p: Array = match_scene.get("_all_players")
		if pres != null and user_p != null:
			pres.begin_goal_celebration(true, user_p, all_p, 0.55, ref_a)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _avg(arr: Array[float]) -> float:
	if arr.is_empty():
		return 0.0
	var s: float = 0.0
	for v in arr:
		s += v
	return s / float(arr.size())


func _max(arr: Array[float]) -> float:
	if arr.is_empty():
		return 0.0
	var m: float = arr[0]
	for v in arr:
		if v > m:
			m = v
	return m


func _percentile(arr: Array[float], pct: float) -> float:
	if arr.is_empty():
		return 0.0
	var cp: Array[float] = arr.duplicate()
	cp.sort()
	var idx: int = clampi(int(floor(float(cp.size() - 1) * pct)), 0, cp.size() - 1)
	return cp[idx]


func _write_json_report() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
	var out_path: String = "%s/phase11_profile_%s.json" % [OUTPUT_DIR, _run_label]
	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_report, "\t"))
		f.close()
		print("SAVED_REPORT: %s" % out_path)


func _print_summary() -> void:
	print("=== PHASE 11 PROFILING COMPLETE [%s] ===" % _run_label.to_upper())
