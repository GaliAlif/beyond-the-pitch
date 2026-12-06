extends Node

## Real-engine End-to-End Runtime QA Driver for Beyond the Pitch.
## Launches with all autoloads active, exercises every scene & gameplay mechanic,
## checks idempotent rewards, tests save/load, and captures real rendered screenshots.

const SCREENSHOT_DIR: String = "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/qa_screenshots"

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _capture_screenshots: bool = true


func _ready() -> void:
	# Detach self to root so scene changes don't destroy the QA driver!
	call_deferred("_detach_and_run")


func _detach_and_run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)

	_capture_screenshots = not DisplayServer.get_name().to_lower().contains("headless")
	if _capture_screenshots:
		DirAccess.make_dir_recursive_absolute(SCREENSHOT_DIR)

	print("=== BEYOND THE PITCH: LIVE RUNTIME E2E QA (Display: %s) ===" % DisplayServer.get_name())
	await _run_all_checks()

	print("=== E2E QA SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	for f in _failures:
		print("  [FAILED] %s" % f)

	get_tree().quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		_failures.append(label)
		push_error("[FAIL] %s" % label)


func _wait_frames(count: int = 3) -> void:
	for _i in range(count):
		await get_tree().process_frame


func _wait_physics(count: int = 3) -> void:
	for _i in range(count):
		await get_tree().physics_frame


func _snap(filename: String) -> void:
	if not _capture_screenshots:
		return
	await _wait_frames(4)
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		var path: String = "%s/%s" % [SCREENSHOT_DIR, filename]
		var err: int = img.save_png(path)
		print("[SNAP] %s (err=%d, %dx%d)" % [path, err, img.get_width(), img.get_height()])


func _run_all_checks() -> void:
	# Clean prior save so New Career vs Continue tests are deterministic
	SaveManager.delete_save()

	# 1. MAIN MENU
	_check(GameManager.go_to_main_menu(), "Transition to MainMenu succeeds")
	await _wait_frames(5)
	var menu: Node = get_tree().current_scene
	_check(menu != null and menu.name == "MainMenu", "MainMenu scene is active")
	var continue_btn: Button = menu.get_node("CenterContainer/MenuPanel/VBox/ButtonBox/ContinueButton") as Button
	_check(continue_btn.disabled, "Continue button disabled when no save exists")
	await _snap("01_main_menu.png")

	# 2. CHARACTER CREATION
	_check(GameManager.go_to_character_creation(), "Transition to CharacterCreation succeeds")
	await _wait_frames(5)
	var cc: Node = get_tree().current_scene
	_check(cc != null and cc.name == "CharacterCreation", "CharacterCreation scene is active")
	var name_input: LineEdit = cc.get_node("Margin/RootVBox/ContentHBox/FormPanel/FormVBox/NameRow/NameInput") as LineEdit
	var pos_opt: OptionButton = cc.get_node("Margin/RootVBox/ContentHBox/FormPanel/FormVBox/PositionOption") as OptionButton
	var ovr_lbl: Label = cc.get_node("Margin/RootVBox/ContentHBox/PreviewPanel/PreviewVBox/PreviewHeader/OvrBox/OvrValueLabel") as Label
	_check(pos_opt.item_count == 10, "CharacterCreation offers all 10 football positions")

	name_input.text = "Arka Kusuma"
	name_input.text_changed.emit("Arka Kusuma")
	# Switch to GK then back to ST and check OVR updates
	pos_opt.select(9)
	pos_opt.item_selected.emit(9)
	await _wait_frames(2)
	var gk_ovr: int = int(ovr_lbl.text)
	pos_opt.select(0)
	pos_opt.item_selected.emit(0)
	await _wait_frames(2)
	var st_ovr: int = int(ovr_lbl.text)
	_check(gk_ovr >= 55 and st_ovr >= 55, "Position selection dynamically calculates valid OVR (GK=%d, ST=%d)" % [gk_ovr, st_ovr])
	await _snap("02_character_creation.png")

	var start_btn: Button = cc.get_node("Margin/RootVBox/FooterHBox/StartButton") as Button
	start_btn.pressed.emit()
	await _wait_frames(6)

	# 3. CAREER DASHBOARD
	var dash: Node = get_tree().current_scene
	_check(dash != null and dash.name == "CareerDashboard", "Start Career transitions to CareerDashboard")
	_check(CareerManager.has_active_career() and CareerManager.player.player_name == "Arka Kusuma", "Created player persists into CareerDashboard")
	var hud_name: Label = dash.get_node("Margin/RootVBox/TopHUD/HUDHBox/IdentityBox/PlayerNameLabel") as Label
	_check(hud_name.text.contains("Arka Kusuma"), "Dashboard HUD displays live player name")
	await _snap("03_career_dashboard_profile.png")

	# 4. TRAINING & RECOVERY
	var train_tab_btn: Button = dash.get_node("Margin/RootVBox/BodyHBox/NavPanel/NavVBox/TrainingBtn") as Button
	train_tab_btn.pressed.emit()
	await _wait_frames(4)
	await _snap("04_career_training.png")

	var p: PlayerData = CareerManager.player
	var init_pace: int = p.pace
	var init_shoot: int = p.shooting
	var init_drib: int = p.dribbling
	var init_pass: int = p.passing
	var init_str: int = p.strength
	var init_pos: int = p.positioning

	# Run all 6 training drills; note level-up grants +15 energy, so verify low-energy guard once energy < 14
	var r1: Dictionary = CareerManager.perform_training("sprint")
	var r2: Dictionary = CareerManager.perform_training("finishing")
	var r3: Dictionary = CareerManager.perform_training("ball_control")
	var r4: Dictionary = CareerManager.perform_training("passing_drill")
	var r5: Dictionary = CareerManager.perform_training("gym")
	var r6: Dictionary = CareerManager.perform_training("tactical_training")
	_check(bool(r1.get("ok")) and bool(r2.get("ok")) and bool(r3.get("ok")) and bool(r4.get("ok")) and bool(r5.get("ok")) and bool(r6.get("ok")), "All 6 training drills succeed while energy is sufficient")
	# Energy is now 7 (< 14 needed for tactical_training) -> MUST BE BLOCKED!
	var r_low: Dictionary = CareerManager.perform_training("tactical_training")
	_check(not bool(r_low.get("ok")), "Training prevented when energy is insufficient (%d < 14)" % p.energy)

	# Test Recovery
	var energy_before_rec: int = p.energy
	var fatigue_before_rec: int = p.fatigue
	var rec_res: Dictionary = CareerManager.perform_recovery("light_rest")
	_check(bool(rec_res.get("ok")) and p.energy > energy_before_rec and p.fatigue < fatigue_before_rec, "Light recovery restores energy (%d->%d) and reduces fatigue (%d->%d)" % [energy_before_rec, p.energy, fatigue_before_rec, p.fatigue])
	var physio_res: Dictionary = CareerManager.perform_recovery("physio_session")
	_check(bool(physio_res.get("ok")), "Sports Physio recovery succeeds")

	_check(p.pace > init_pace and p.shooting > init_shoot and p.dribbling > init_drib and p.passing > init_pass and p.strength > init_str and p.positioning > init_pos, "All 6 training drills increased their target attributes")
	_check(p.level >= 2, "Training XP triggered level up (level=%d)" % p.level)

	# Check Matchday tab & News tab
	var matchday_btn: Button = dash.get_node("Margin/RootVBox/BodyHBox/NavPanel/NavVBox/MatchdayBtn") as Button
	matchday_btn.pressed.emit()
	await _wait_frames(3)
	await _snap("05_career_matchday.png")

	# 5. MATCH INITIALIZATION
	_check(GameManager.go_to_match(), "Transition to FootballMatch succeeds")
	await _wait_frames(6)
	var match_scene: Node = get_tree().current_scene
	_check(match_scene != null and match_scene.name == "FootballMatch", "FootballMatch scene is active")

	var ball: MatchBall = match_scene.get_node("MatchBall") as MatchBall
	var match_input: MatchInput = match_scene.get_node("MatchInput") as MatchInput
	var players_layer: Node2D = match_scene.get_node("PlayersLayer") as Node2D
	var touch_controls: Control = match_scene.get_node("HUDLayer/HUDRoot/TouchControls") as Control
	_check(players_layer.get_child_count() == 22, "Match spawned 22 footballers (11v11)")

	# Find user player, a teammate, and opponent GK
	var user_player: MatchFootballer = null
	var home_mate: MatchFootballer = null
	var away_gk: MatchFootballer = null
	for c in players_layer.get_children():
		var fb: MatchFootballer = c as MatchFootballer
		if fb == null:
			continue
		if fb.is_user_controlled:
			user_player = fb
		elif fb.team_id == 0 and not fb.is_goalkeeper and home_mate == null:
			home_mate = fb
		elif fb.team_id == 1 and fb.is_goalkeeper:
			away_gk = fb
	_check(user_player != null and home_mate != null and away_gk != null, "User player, teammate, and opponent GK exist")

	# Skip kickoff banner cleanly to enter PLAYING immediately for deterministic gameplay test
	match_scene.set("_phase_timer", 0.01)
	await _wait_physics(4)
	_check(MatchManager.state == MatchManager.MatchState.PLAYING and ball.is_active, "Match transitions from KICKOFF to PLAYING and activates ball")

	# 6. PLAYER MOVEMENT (Windows Keyboard + Android Touch VirtualJoystick -> shared MatchInput)
	var start_pos: Vector2 = user_player.global_position
	Input.action_press("move_right")
	Input.action_press("action_sprint")
	await _wait_physics(10)
	Input.action_release("move_right")
	Input.action_release("action_sprint")
	_check(user_player.global_position.x > start_pos.x + 12.0, "Windows keyboard WASD + Sprint moves player responsively (dx=%.1f)" % (user_player.global_position.x - start_pos.x))
	_check(user_player.match_stamina < 100.0, "Sprinting drains match stamina (%.1f)" % user_player.match_stamina)

	# Test Android VirtualJoystick real ScreenTouch + ScreenDrag events
	touch_controls.visible = true
	await _wait_frames(2)
	var joy: VirtualJoystick = touch_controls.get_node("LeftMargin/VirtualJoystick") as VirtualJoystick
	var joy_center: Vector2 = joy.size * 0.5
	var touch_down := InputEventScreenTouch.new()
	touch_down.index = 0
	touch_down.pressed = true
	touch_down.position = joy_center + Vector2(40.0, 0.0)
	joy._gui_input(touch_down)
	_check(match_input.get_move_vector().x > 0.5, "Android VirtualJoystick ScreenTouch drives shared MatchInput (x=%.2f)" % match_input.get_move_vector().x)
	var touch_up := InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.pressed = false
	touch_up.position = joy_center
	joy._gui_input(touch_up)
	_check(match_input.get_move_vector().length() < 0.05, "Android VirtualJoystick release zeroes MatchInput cleanly")
	touch_controls.visible = false
	await _snap("06_match_gameplay.png")

	# 7. BALL POSSESSION (clean open area pickup on 2200x1360 pitch)
	user_player.global_position = PitchGeometry.normalized_to_world(Vector2(0.32, 0.25), 1)
	user_player.pickup_block_timer = 0.0
	ball.release_owner()
	ball.velocity = Vector2.ZERO
	ball.global_position = user_player.global_position + Vector2(10.0, 0.0)
	await _wait_physics(3)
	_check(ball.owner_player == user_player, "Player gains ball possession when moving onto loose ball")

	# 8. PASSING & RECEPTION COMPLETION
	home_mate.global_position = user_player.global_position + Vector2(105.0, 0.0)
	home_mate.velocity = Vector2.ZERO
	var passes_before: int = MatchManager.current_stats.passes
	var comp_before: int = MatchManager.current_stats.successful_passes
	match_input.set_virtual_move(Vector2.RIGHT)
	match_input.trigger_virtual_pass()
	await _wait_physics(2)
	match_input.set_virtual_move(Vector2.ZERO)
	_check(MatchManager.current_stats.passes == passes_before + 1, "Pass action increments passes stat")
	_check(ball.owner_player != user_player and ball.velocity.length() > 150.0, "Pass launches ball with velocity toward teammate (v=%.1f)" % ball.velocity.length())
	var pass_received: bool = false
	for _pf in range(30):
		await _wait_physics(1)
		if MatchManager.current_stats.successful_passes > comp_before:
			pass_received = true
			break
	_check(pass_received, "Teammate receives pass and credits successful_passes (%d/%d)" % [MatchManager.current_stats.successful_passes, MatchManager.current_stats.passes])

	# Wait briefly for AI & GK physics to step and confirm GK tracks ball
	var gk_start_y: float = away_gk.global_position.y
	ball.release_owner()
	ball.global_position = Vector2(PitchGeometry.RIGHT_PENALTY_RECT.position.x - 100.0, PitchGeometry.GOAL_Y_MIN + 12.0)
	ball.velocity = Vector2.ZERO
	await _wait_physics(15)
	_check(away_gk.global_position.y < gk_start_y - 2.0, "Goalkeeper tracks ball Y position dynamically (dy=%.1f)" % (away_gk.global_position.y - gk_start_y))

	# 9 & 10. SHOOTING, GOAL DETECTION & LIVE HUD SYNC (plus Touch UI screenshot!)
	touch_controls.visible = true
	await _snap("07_match_touch_controls.png")

	# Move GK out of line slightly and position user cleanly in box to test real shot -> goal detection
	away_gk.global_position = Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 38.0, PitchGeometry.GOAL_Y_MAX + 12.0)
	away_gk.velocity = Vector2.ZERO
	user_player.global_position = Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 135.0, PitchGeometry.GOAL_Y_MIN + 56.0)
	user_player.velocity = Vector2.ZERO
	user_player.facing_dir = Vector2.RIGHT
	ball.steal_lock_timer = 0.0
	ball.global_position = user_player.global_position + Vector2(14.0, 0.0)
	ball.velocity = Vector2.ZERO
	ball.height = 0.0
	ball.set_owner_player(user_player, true)
	var shots_before: int = MatchManager.current_stats.shots
	var goals_before: int = MatchManager.current_stats.goals
	match_input.set_virtual_move(Vector2(1.0, 0.0))
	match_input.trigger_virtual_shoot()
	await _wait_physics(2)
	match_input.set_virtual_move(Vector2.ZERO)
	_check(MatchManager.current_stats.shots == shots_before + 1, "Shoot action increments shots stat")

	# Step physics up to 45 frames for shot to travel into goal mouth
	var scored: bool = false
	for _f in range(45):
		await _wait_physics(1)
		if MatchManager.current_stats.player_team_score > 0:
			scored = true
			break
	_check(scored, "Shot enters goal mouth and triggers Goal Detection (score=%d-%d)" % [MatchManager.current_stats.player_team_score, MatchManager.current_stats.opponent_team_score])
	_check(MatchManager.current_stats.goals == goals_before + 1, "User goal credited in MatchStats")
	var live_stats_lbl: Label = match_scene.get_node("HUDLayer/HUDRoot/TopBar/StatsPanel/StatsHBox/PlayerStatsLabel") as Label
	_check(live_stats_lbl.text.contains("G:1"), "Live Match HUD immediately reflects G:1 during Goal Celebration (%s)" % live_stats_lbl.text)
	await _snap("08_match_goal_banner.png")

	# Resume from goal celebration to PLAYING and verify center reset
	match_scene.set("_phase_timer", 0.01)
	await _wait_physics(4)
	_check(MatchManager.state == MatchManager.MatchState.PLAYING, "Match resumes PLAYING after goal celebration")
	_check(ball.global_position.distance_to(MatchBall.PITCH_RECT.get_center()) < 35.0, "Ball resets to center circle after goal")

	# 11 & 12. MATCH TIMER & MATCH COMPLETION
	MatchManager.advance_clock(MatchManager.match_duration_seconds)
	await _wait_physics(3)
	_check(MatchManager.state == MatchManager.MatchState.FULL_TIME, "Match reaches FULL_TIME when timer completes")

	# Complete full-time banner transition -> MatchSummary
	match_scene.set("_phase_timer", 0.01)
	await _wait_frames(8)
	var summary_scene: Node = get_tree().current_scene
	_check(summary_scene != null and summary_scene.name == "MatchSummary", "Full time transitions cleanly to MatchSummary")
	await _snap("09_match_summary.png")

	# 13. XP, REWARDS & DOUBLE-APPLICATION GUARD
	var stats: MatchStats = MatchManager.current_stats
	_check(stats.rewards_applied, "Match rewards applied at match completion")
	_check(CareerManager.player.matches_played == 1 and CareerManager.player.goals >= 1, "Career stats updated after match (matches=%d, goals=%d)" % [CareerManager.player.matches_played, CareerManager.player.goals])

	var xp_snap: int = CareerManager.player.xp
	var lvl_snap: int = CareerManager.player.level
	var money_snap: int = CareerManager.player.money
	var matches_snap: int = CareerManager.player.matches_played
	var dup_res: Dictionary = MatchManager.apply_rewards_once()
	_check(bool(dup_res.get("already_applied", false)), "Second apply_rewards_once() blocked as already_applied")
	_check(CareerManager.player.xp == xp_snap and CareerManager.player.level == lvl_snap and CareerManager.player.money == money_snap and CareerManager.player.matches_played == matches_snap, "Career XP/Level/Money/Matches unchanged after duplicate reward call")

	# Return to Career Dashboard from MatchSummary
	var sum_cont_btn: Button = summary_scene.get_node("Center/SummaryPanel/VBox/ContinueBtn") as Button
	sum_cont_btn.pressed.emit()
	await _wait_frames(6)
	_check(get_tree().current_scene != null and get_tree().current_scene.name == "CareerDashboard", "MatchSummary returns cleanly to CareerDashboard")

	# 14. SAVE & LOAD PERSISTENCE + WINDOW RESIZE CHECK
	var save_res: Dictionary = CareerManager.save_current_career()
	_check(bool(save_res.get("ok")), "Career saves cleanly to user://career_save.json")
	var expected_money: int = CareerManager.player.money
	var expected_goals: int = CareerManager.player.goals
	var expected_ovr: int = CareerManager.player.calculate_overall()

	# Clear in-memory player and reload from disk
	CareerManager.player = null
	var load_res: Dictionary = CareerManager.load_saved_career()
	_check(bool(load_res.get("ok")), "Career loads cleanly from user://career_save.json")
	_check(CareerManager.player.player_name == "Arka Kusuma" and CareerManager.player.money == expected_money and CareerManager.player.goals == expected_goals and CareerManager.player.calculate_overall() == expected_ovr, "Loaded career matches saved identity, money, goals, and OVR")

	# Verify Main Menu Continue button is now enabled!
	GameManager.go_to_main_menu()
	await _wait_frames(5)
	var menu2: Node = get_tree().current_scene
	var cont2: Button = menu2.get_node("CenterContainer/MenuPanel/VBox/ButtonBox/ContinueButton") as Button
	_check(not cont2.disabled, "Main Menu Continue button enabled when valid save exists")

	# Platform QA: Window resizing (16:9 smaller + Android 20:9 ultrawide aspect ratio) & Audio mute toggle
	if _capture_screenshots:
		DisplayServer.window_set_size(Vector2i(960, 540))
		await _wait_frames(3)
		_check(DisplayServer.window_get_size().x == 960, "Window resizes cleanly to 960x540 (16:9)")
		DisplayServer.window_set_size(Vector2i(1000, 450))
		await _wait_frames(3)
		_check(DisplayServer.window_get_size().x == 1000, "Window handles Android 20:9 ultrawide aspect ratio (1000x450)")
		DisplayServer.window_set_size(Vector2i(1280, 720))
		await _wait_frames(3)

	var muted_on: bool = AudioManager.toggle_mute()
	var muted_off: bool = AudioManager.toggle_mute()
	_check(muted_on and not muted_off, "AudioManager mute/unmute toggle functions cleanly")

	# Clean up test save so user starts fresh (or leave clean state)
	SaveManager.delete_save()
