extends Node2D

## Main playable top-down 2D 11v11 football match controller.
## Coordinates data-driven 11v11 TeamRoster/FormationData spawning, PitchGeometry,
## MatchCamera, TacticalMinimap, MatchInput, MatchBall, MatchAIController, and MatchManager lifecycle.

const FOOTBALLER_SCENE: PackedScene = preload("res://scenes/match/match_footballer.tscn")

@export var match_duration_seconds: float = 90.0
@export var home_formation_id: String = "4-3-3"
@export var away_formation_id: String = "4-4-2"
@export var default_match_mode: int = SquadMatchBridge.MatchMode.EXHIBITION

@onready var _pitch_renderer: PitchRenderer = $PitchRenderer
@onready var _match_camera: MatchCamera = $MatchCamera
@onready var _match_input: MatchInput = $MatchInput
@onready var _ai_controller: MatchAIController = $MatchAIController
@onready var _ball: MatchBall = $MatchBall
@onready var _players_layer: Node2D = $PlayersLayer

# HUD references
@onready var _home_name_label: Label = $HUDLayer/HUDRoot/TopBar/ScorePanel/ScoreHBox/HomeNameLabel
@onready var _score_label: Label = $HUDLayer/HUDRoot/TopBar/ScorePanel/ScoreHBox/ScoreLabel
@onready var _away_name_label: Label = $HUDLayer/HUDRoot/TopBar/ScorePanel/ScoreHBox/AwayNameLabel
@onready var _clock_label: Label = $HUDLayer/HUDRoot/TopBar/ScorePanel/ScoreHBox/ClockLabel
@onready var _player_stats_label: Label = $HUDLayer/HUDRoot/TopBar/StatsPanel/StatsHBox/PlayerStatsLabel
@onready var _stamina_bar: ProgressBar = $HUDLayer/HUDRoot/TopBar/StatsPanel/StatsHBox/StaminaBar
@onready var _cam_toggle_btn: Button = $HUDLayer/HUDRoot/TopBar/CamToggleBtn
@onready var _touch_toggle_btn: Button = $HUDLayer/HUDRoot/TopBar/TouchToggleBtn
@onready var _pause_btn: Button = $HUDLayer/HUDRoot/TopBar/PauseBtn

@onready var _banner_panel: PanelContainer = $HUDLayer/HUDRoot/BannerCenter/BannerPanel
@onready var _banner_title: Label = $HUDLayer/HUDRoot/BannerCenter/BannerPanel/BannerVBox/BannerTitle
@onready var _banner_sub: Label = $HUDLayer/HUDRoot/BannerCenter/BannerPanel/BannerVBox/BannerSub

@onready var _pause_overlay: ColorRect = $HUDLayer/HUDRoot/PauseOverlay
@onready var _resume_btn: Button = $HUDLayer/HUDRoot/PauseOverlay/Center/PausePanel/VBox/ResumeBtn
@onready var _end_match_btn: Button = $HUDLayer/HUDRoot/PauseOverlay/Center/PausePanel/VBox/EndMatchBtn
@onready var _touch_controls: Control = $HUDLayer/HUDRoot/TouchControls
@onready var _tactical_minimap: TacticalMinimap = $HUDLayer/HUDRoot/TacticalMinimap
@onready var _control_hud: PlayerControlHUD = $HUDLayer/HUDRoot/PlayerControlHUD

var home_roster: TeamRoster = null
var away_roster: TeamRoster = null
var active_match_mode: int = SquadMatchBridge.MatchMode.EXHIBITION
var initialization_ok: bool = false
var last_init_error_codes: Array[String] = []
var last_init_errors: Array[String] = []
var home_roster_used_fallback: bool = false
var away_roster_used_fallback: bool = false

var _home_club: Dictionary = {}
var _away_club: Dictionary = {}
var _all_players: Array[MatchFootballer] = []
var _home_players: Array[MatchFootballer] = []
var _away_players: Array[MatchFootballer] = []
var _user_player: MatchFootballer = null
var _career_pro_player: MatchFootballer = null
var _action_system: FootballActionSystem = FootballActionSystem.new()

# Phase 7 Modular Referee & Match Rules components
var _referee_config: RefereeConfig = RefereeConfig.new()
var _rules_system: MatchRulesSystem = MatchRulesSystem.new()
var _referee_system: RefereeSystem = RefereeSystem.new()
var _offside_system: OffsideSystem = OffsideSystem.new()
var _restart_controller: MatchRestartController = MatchRestartController.new()
var _last_referee_usec: int = 0
var _just_restarted_exempt_offside: bool = false
var _attack_dirs_map: Dictionary = {0: 1, 1: -1}

# Phase 8 Unified Player Control & Switching manager
var _control_manager: PlayerControlManager = PlayerControlManager.new()

# Phase 9 16-Bit Match Presentation & Referee Visual Entity
var _presentation: MatchPresentationManager = MatchPresentationManager.new()
var _referee_anim: RefereeAnimationController = null
var _event_flash_rect: ColorRect = null

var _phase_timer: float = 0.0
var _pending_full_time_transition: bool = false
var _is_paused: bool = false

# Phase 11 HUD dirty-tracking caches (eliminates redundant 60 Hz string/dict/theme churn)
var _hud_last_goals: int = -1
var _hud_last_assists: int = -1
var _hud_last_shots: int = -1
var _hud_last_spasses: int = -1
var _hud_last_passes: int = -1
var _hud_last_tackles: int = -1
var _hud_last_form: String = ""
var _hud_last_stamina: float = -1.0
var _hud_last_stamina_tier: int = -1
var _hud_last_ctrl_player: Node = null
var _hud_last_ctrl_spec: bool = false
var _hud_last_ctrl_sw: int = -1
var _hud_last_ctrl_aim: bool = false
var _hud_last_ctrl_sp_type: String = ""


func _ready() -> void:
	active_match_mode = CareerManager.consume_pending_match_mode(default_match_mode)
	initialization_ok = false
	last_init_error_codes.clear()
	last_init_errors.clear()
	home_roster_used_fallback = false
	away_roster_used_fallback = false

	# Allow standalone scene preview in Godot editor if launched directly as EXHIBITION
	if not CareerManager.has_active_career():
		if active_match_mode == SquadMatchBridge.MatchMode.CAREER_FIXTURE:
			_abort_match_initialization([SquadMatchBridge.ERR_CAREER_PRO_INVALID], ["Cannot start career fixture: no active career loaded."])
			return
		CareerManager.start_new_career("Bima Pratama", 16, "Indonesia", "ST", "Right")

	_home_club = CareerManager.get_current_club()
	_away_club = CareerManager.get_next_opponent_club()

	# Phase 13.1: Validate and build BOTH rosters via SquadMatchBridge BEFORE MatchManager.start_match()
	# so failed CAREER_FIXTURE validation stops cleanly with zero partial match state and zero duplicate builds.
	var built: Dictionary = _build_validated_rosters(_home_club, _away_club, home_formation_id, away_formation_id)
	if not bool(built.get("ok", false)):
		_abort_match_initialization(
			built.get("error_codes", []) as Array,
			built.get("errors", []) as Array
		)
		return

	var prebuilt_home: TeamRoster = built["home_roster"] as TeamRoster
	var prebuilt_away: TeamRoster = built["away_roster"] as TeamRoster

	MatchManager.start_match(_home_club, _away_club, match_duration_seconds)

	_home_name_label.text = str(_home_club.get("short_name", "GYF"))
	_away_name_label.text = str(_away_club.get("short_name", "PBU"))

	if _touch_controls.has_method("bind_match_input"):
		_touch_controls.call("bind_match_input", _match_input)

	_ball.goal_entered.connect(_on_ball_goal_entered)
	_ball.ball_out_of_play.connect(_on_ball_out_of_play)
	_ball.pass_launched.connect(_on_ball_pass_launched)
	_ball.ball_trapped.connect(_on_ball_trapped)
	MatchManager.score_changed.connect(_on_score_changed)
	MatchManager.time_updated.connect(_on_time_updated)
	MatchManager.half_time_reached.connect(_on_half_time_reached)
	MatchManager.match_finished.connect(_on_match_finished)

	_cam_toggle_btn.pressed.connect(_on_cam_toggle_pressed)
	_match_camera.mode_changed.connect(_on_camera_mode_changed)
	_touch_toggle_btn.pressed.connect(_on_touch_toggle_pressed)
	_pause_btn.pressed.connect(_toggle_pause)
	_resume_btn.pressed.connect(_toggle_pause)
	_end_match_btn.pressed.connect(_on_end_match_early_pressed)

	if not _spawn_teams(CareerManager.player, _home_club, _away_club, home_formation_id, away_formation_id, prebuilt_home, prebuilt_away):
		MatchManager.reset_match()
		_abort_match_initialization([SquadMatchBridge.ERR_ROSTER_VALIDATION_FAILED], ["Failed to spawn validated match rosters."])
		return

	initialization_ok = true
	CareerManager.last_match_init_result = {
		"ok": true,
		"mode": active_match_mode,
		"home_used_fallback": home_roster_used_fallback,
		"away_used_fallback": away_roster_used_fallback,
		"error_codes": [],
		"errors": []
	}
	_setup_presentation_layer()
	_reset_positions_for_kickoff()
	_presentation.on_kickoff(_referee_anim)
	_refresh_camera_button_label()
	_update_live_player_hud()
	_show_banner("KICK OFF!", "%s (%s) vs %s (%s)" % [
		str(_home_club.get("name", "Home")),
		home_formation_id,
		str(_away_club.get("name", "Away")),
		away_formation_id
	], 1.5)
	AudioManager.play_sfx("whistle")


func _abort_match_initialization(codes: Array, errs: Array) -> void:
	initialization_ok = false
	last_init_error_codes.clear()
	last_init_errors.clear()
	for c in codes:
		last_init_error_codes.append(String(c))
	for e in errs:
		last_init_errors.append(String(e))
	home_roster = null
	away_roster = null
	_all_players.clear()
	_home_players.clear()
	_away_players.clear()
	_user_player = null
	_career_pro_player = null
	set_physics_process(false)
	CareerManager.last_match_init_result = {
		"ok": false,
		"mode": active_match_mode,
		"error_codes": last_init_error_codes.duplicate(),
		"errors": last_init_errors.duplicate()
	}
	push_warning("FootballMatch: Initialization halted (%s): %s" % [
		", ".join(PackedStringArray(last_init_error_codes)),
		"; ".join(PackedStringArray(last_init_errors))
	])


func _build_validated_rosters(
	home_club: Dictionary,
	away_club: Dictionary,
	p_home_formation: String,
	p_away_formation: String
) -> Dictionary:
	var home_res: Dictionary = CareerManager.build_match_roster_for_club(
		0, home_club, p_home_formation, 1, true, active_match_mode
	)
	if not bool(home_res.get("ok", false)):
		return home_res

	var away_res: Dictionary = CareerManager.build_match_roster_for_club(
		1, away_club, p_away_formation, -1, false, active_match_mode
	)
	if not bool(away_res.get("ok", false)):
		return away_res

	home_roster_used_fallback = bool(home_res.get("used_fallback", false))
	away_roster_used_fallback = bool(away_res.get("used_fallback", false))
	return {
		"ok": true,
		"home_roster": home_res["roster"],
		"away_roster": away_res["roster"],
		"error_codes": [],
		"errors": []
	}


func _exit_tree() -> void:
	if MatchManager.score_changed.is_connected(_on_score_changed):
		MatchManager.score_changed.disconnect(_on_score_changed)
	if MatchManager.time_updated.is_connected(_on_time_updated):
		MatchManager.time_updated.disconnect(_on_time_updated)
	if MatchManager.half_time_reached.is_connected(_on_half_time_reached):
		MatchManager.half_time_reached.disconnect(_on_half_time_reached)
	if MatchManager.match_finished.is_connected(_on_match_finished):
		MatchManager.match_finished.disconnect(_on_match_finished)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.physical_keycode == KEY_C:
			_on_cam_toggle_pressed()


func apply_formations(p_home_formation: String, p_away_formation: String) -> bool:
	var hf: FormationData = FormationData.get_formation(p_home_formation)
	var af: FormationData = FormationData.get_formation(p_away_formation)
	if hf == null or af == null:
		push_error("FootballMatch: Cannot apply invalid formation(s): %s / %s" % [p_home_formation, p_away_formation])
		return false
	home_formation_id = hf.id
	away_formation_id = af.id
	var ok: bool = _spawn_teams(CareerManager.player, _home_club, _away_club, home_formation_id, away_formation_id)
	if ok:
		_reset_positions_for_kickoff()
		_update_live_player_hud()
	return ok


func _spawn_teams(
	_user_data: PlayerData,
	home_club: Dictionary,
	away_club: Dictionary,
	p_home_formation: String,
	p_away_formation: String,
	prebuilt_home: TeamRoster = null,
	prebuilt_away: TeamRoster = null
) -> bool:
	# Cleanly free any previous match entities immediately to avoid duplicate nodes
	for child in _players_layer.get_children():
		_players_layer.remove_child(child)
		child.queue_free()
	_all_players.clear()
	_home_players.clear()
	_away_players.clear()
	_user_player = null
	_career_pro_player = null

	var home_form: FormationData = FormationData.get_formation(p_home_formation)
	var away_form: FormationData = FormationData.get_formation(p_away_formation)
	if home_form == null or away_form == null:
		push_error("FootballMatch: Missing validated FormationData for spawning.")
		return false

	if prebuilt_home != null and prebuilt_away != null:
		home_roster = prebuilt_home
		away_roster = prebuilt_away
	else:
		var built: Dictionary = _build_validated_rosters(home_club, away_club, home_form.id, away_form.id)
		if not bool(built.get("ok", false)):
			push_error("FootballMatch: Roster validation failed: %s" % "; ".join(PackedStringArray(built.get("errors", []))))
			return false
		home_roster = built["home_roster"] as TeamRoster
		away_roster = built["away_roster"] as TeamRoster

	var home_valid: Dictionary = home_roster.validate()
	if not bool(home_valid.get("ok", false)):
		push_error("FootballMatch: Invalid home roster: %s" % str(home_valid.get("error", "")))
		return false
	var away_valid: Dictionary = away_roster.validate()
	if not bool(away_valid.get("ok", false)):
		push_error("FootballMatch: Invalid away roster: %s" % str(away_valid.get("error", "")))
		return false

	_spawn_roster_starters(home_roster, home_form, _home_players)
	_spawn_roster_starters(away_roster, away_form, _away_players)

	_control_manager.initialize(_home_players, _career_pro_player, 0, _ai_controller)
	_sync_controlled_player_state()
	if _career_pro_player != null:
		MatchManager.set_career_pro_appearance(true)

	_tactical_minimap.bind_match_entities(_all_players, _ball)
	if _ai_controller != null:
		_ai_controller.configure_teams(home_form.id, away_form.id)
	return true


func _spawn_roster_starters(
	roster: TeamRoster,
	formation: FormationData,
	target_team_list: Array[MatchFootballer]
) -> void:
	for entry in roster.starters:
		# Strict guard: never spawn substitutes onto the pitch
		if entry.is_substitute or not entry.is_starter:
			continue
		var entity: MatchFootballer = FOOTBALLER_SCENE.instantiate() as MatchFootballer
		entity.name = entry.player_id
		_players_layer.add_child(entity)

		var world_pos: Vector2 = formation.get_slot_world_position(entry.formation_slot, roster.attack_direction)
		var start_as_user: bool = entry.is_career_pro
		entity.action_system = _action_system
		entity.configure_from_roster(entry, world_pos, roster.attack_direction, start_as_user)
		entity.tackle_evaluated.connect(_on_player_tackle_evaluated)
		if entry.team_id == 0:
			entity.pass_requested.connect(_on_user_pass_requested)

		if start_as_user:
			_career_pro_player = entity
			_user_player = entity

		target_team_list.append(entity)
		_all_players.append(entity)


func _setup_presentation_layer() -> void:
	if _referee_anim == null:
		_referee_anim = RefereeAnimationController.new()
		_referee_anim.name = "MatchRefereeVisual"
		add_child(_referee_anim)
	if _event_flash_rect == null:
		var hud_root: Control = $HUDLayer/HUDRoot as Control
		if hud_root != null:
			_event_flash_rect = ColorRect.new()
			_event_flash_rect.name = "PresentationFlashRect"
			_event_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
			_event_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_event_flash_rect.color = Color(0.0, 0.0, 0.0, 0.0)
			hud_root.add_child(_event_flash_rect)
			hud_root.move_child(_event_flash_rect, 0)


func _step_presentation(delta: float) -> void:
	var focus_pos: Vector2 = _user_player.global_position if (_user_player != null and is_instance_valid(_user_player)) else _ball.global_position
	_presentation.step(delta, _all_players, _ball.global_position, focus_pos, _referee_anim, _referee_system.advantage_active)
	if _event_flash_rect != null:
		if _presentation.event_flash_timer > 0.0:
			var a: float = clampf(_presentation.event_flash_timer / 0.50, 0.0, 1.0) * _presentation.event_flash_color.a
			_event_flash_rect.color = Color(_presentation.event_flash_color.r, _presentation.event_flash_color.g, _presentation.event_flash_color.b, a)
		elif _event_flash_rect.color.a > 0.001:
			_event_flash_rect.color = Color(0.0, 0.0, 0.0, 0.0)


func _reset_positions_for_kickoff() -> void:
	_presentation.end_goal_celebration(_all_players)
	if _referee_anim != null and is_instance_valid(_referee_anim):
		_referee_anim.reset_to_center()
	for p in _all_players:
		if is_instance_valid(p):
			p.reset_to_home()
	_ball.reset_to_center()
	_ball.is_active = false
	_action_system.reset()
	_offside_system.reset()
	_restart_controller.reset()
	_just_restarted_exempt_offside = false
	if _ai_controller != null:
		_ai_controller.reset_tactics()
	_match_input.clear_buffers()
	if _match_camera != null:
		_match_camera.snap_to_focus()
	if _tactical_minimap != null:
		_tactical_minimap.queue_redraw()


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("ui_pause") and MatchManager.state != MatchManager.MatchState.FULL_TIME:
		_toggle_pause()
		return

	if _is_paused:
		return

	if _phase_timer > 0.0:
		_step_presentation(delta)
		_phase_timer = maxf(0.0, _phase_timer - delta)
		if _phase_timer <= 0.0:
			_on_phase_timer_finished()
		return

	# Controlled Phase 7/8 set-piece / stoppage restart pathway (blocks live actions & illegal switching)
	if MatchManager.state == MatchManager.MatchState.SET_PIECE and _restart_controller.is_waiting_restart:
		var sp_type: String = _restart_controller.get_active_restart_type()
		var sp_team: int = _restart_controller.get_active_awarded_team()
		var sp_move: Vector2 = _match_input.get_move_vector()
		var sp_switch: bool = _match_input.consume_switch()
		var sp_ctrl: Dictionary = _control_manager.step_set_piece_control(
			delta, sp_type, sp_team, sp_move, sp_switch,
			_home_players, _home_players, _away_players, _restart_controller, _ai_controller
		)
		if bool(sp_ctrl.get("taker_changed", false)):
			_sync_controlled_player_state()
			AudioManager.play_sfx("ui_click", -4.0)
		if bool(sp_ctrl.get("aim_changed", false)) and _banner_panel.visible:
			_banner_panel.visible = false

		var user_kick: bool = false
		if not _control_manager.is_spectator_mode and _user_player != null and _restart_controller.get_active_taker() == _user_player:
			var want_shoot: bool = _match_input.consume_shoot()
			var want_pass: bool = _match_input.consume_pass()
			if want_shoot or want_pass:
				if want_shoot and sp_type == "direct_free_kick":
					_restart_controller.active_setup["use_shoot_action"] = true
					_restart_controller.active_setup["kick_type"] = int(BallTrajectory.KickType.FINESSE_SHOT if _match_input.is_finesse_modifier() else BallTrajectory.KickType.POWER_SHOT)
					_restart_controller.active_setup["kick_charge"] = maxf(0.35, _match_input.get_last_shoot_charge())
				elif want_pass and sp_type == "direct_free_kick":
					_restart_controller.active_setup["use_shoot_action"] = false
					_restart_controller.active_setup["kick_type"] = int(BallTrajectory.KickType.GROUND_PASS)
				elif want_shoot and sp_type == "penalty":
					_restart_controller.active_setup["kick_charge"] = maxf(0.45, _match_input.get_last_shoot_charge())
				user_kick = true
		else:
			# Discard illegal buffered inputs during opponent set-piece or Spectator Mode
			_match_input.consume_shoot()
			_match_input.consume_pass()
			_match_input.consume_tackle()

		var r_ev: Dictionary = _restart_controller.step_restart(
			delta, _home_players, _away_players, _ball, _rules_system, _ai_controller, user_kick
		)
		_step_presentation(delta)
		_update_live_player_hud()
		if bool(r_ev.get("resumed", false)):
			_control_manager.end_set_piece_control()
			var done_type: String = str(r_ev.get("restart_type", ""))
			_presentation.on_restart_executed(done_type, _referee_anim)
			_just_restarted_exempt_offside = done_type in ["goal_kick", "corner", "throw_in"]
			_banner_panel.visible = false
			MatchManager.set_state(MatchManager.MatchState.PLAYING)
			AudioManager.play_sfx("whistle")
		return

	if MatchManager.state != MatchManager.MatchState.PLAYING:
		return

	# Keep Phase 7/8 restart/referee controllers cleanly synced if PLAYING was entered externally
	if _restart_controller.is_waiting_restart:
		_restart_controller.reset()
		_control_manager.end_set_piece_control()
		_referee_system.pending_foul.clear()
		if _ai_controller != null:
			_ai_controller.configure_set_piece(false, "", -1, false)
	if _rules_system.state != MatchRulesSystem.FlowState.LIVE:
		_rules_system.transition_to(MatchRulesSystem.FlowState.LIVE, "sync_playing")

	MatchManager.advance_clock(delta)
	if MatchManager.state != MatchManager.MatchState.PLAYING:
		return

	_step_player_control(delta)
	_step_user_player(delta)
	_ai_controller.step_all(_all_players, _ball, delta)
	_step_unified_actions(delta)
	var loose_ev: Dictionary = _ball.process_loose_interactions(_all_players)
	if str(loose_ev.get("action", "")) == "gk_parry":
		_ai_controller.notify_gk_parry(loose_ev.get("player", null) as Node)
	_step_referee_and_offside(delta)
	_step_presentation(delta)
	_update_live_player_hud()


func _step_unified_actions(delta: float) -> void:
	var ev: Dictionary = _action_system.step_match_actions(_all_players, _ball, delta)
	var ev_type: String = str(ev.get("event", "none"))
	if ev_type == "none":
		return

	var cfg: BallPhysicsConfig = _ball.config if _ball.config != null else BallPhysicsConfig.new()
	match ev_type:
		"interception":
			var interceptor: MatchFootballer = ev.get("player", null) as MatchFootballer
			var inter: Dictionary = ev.get("interception", {}) as Dictionary
			if interceptor != null and is_instance_valid(interceptor):
				interceptor.trigger_action_feedback("INTERCEPT", 0.34)
				if interceptor.is_career_pro:
					MatchManager.record_interception(true)
				if str(inter.get("outcome", "none")) == "clean_intercept":
					_ball.set_owner_player(interceptor, false)
					AudioManager.play_sfx("pass", -3.0)
				else:
					var dvel: Vector2 = inter.get("deflect_velocity", -_ball.velocity * 0.4) as Vector2
					_ball.release_owner()
					_ball.physics.apply_impulse(dvel, 48.0, Vector3.ZERO, 0.0, cfg)
					_ball.control.contest_lock_timer = 0.14
					interceptor.pickup_block_timer = 0.16
					AudioManager.play_sfx("tackle", -4.0)

		"shoulder_challenge":
			var ch: MatchFootballer = ev.get("challenger", null) as MatchFootballer
			var ca: MatchFootballer = ev.get("carrier", null) as MatchFootballer
			var duel: Dictionary = ev.get("duel", {}) as Dictionary
			if ch != null and ca != null and is_instance_valid(ch) and is_instance_valid(ca):
				ch.apply_duel_impulse(duel.get("challenger_push_vel", Vector2.ZERO) as Vector2, float(duel.get("challenger_stun", 0.0)), "DUEL")
				ca.apply_duel_impulse(duel.get("carrier_push_vel", Vector2.ZERO) as Vector2, float(duel.get("carrier_stun", 0.0)), "DUEL")
				AudioManager.play_sfx("tackle", -5.0)
				if bool(duel.get("ball_dislodged", false)) and _ball.owner_player == ca:
					ca.pickup_block_timer = maxf(ca.pickup_block_timer, 0.35)
					_ball.release_owner()
					var loose_dir: Vector2 = (ch.facing_dir if ch.facing_dir.length_squared() > 0.01 else Vector2.RIGHT).normalized()
					_ball.physics.apply_impulse(loose_dir * 135.0, 22.0, Vector3.ZERO, 0.0, cfg)

		"shielding_contest":
			var ch_s: MatchFootballer = ev.get("challenger", null) as MatchFootballer
			var ca_s: MatchFootballer = ev.get("carrier", null) as MatchFootballer
			var sc: Dictionary = ev.get("duel", {}) as Dictionary
			if ch_s != null and ca_s != null and is_instance_valid(ch_s) and is_instance_valid(ca_s):
				ch_s.apply_duel_impulse(sc.get("challenger_push_vel", Vector2.ZERO) as Vector2, float(sc.get("challenger_stun", 0.0)), "DUEL")
				ca_s.apply_duel_impulse(sc.get("carrier_push_vel", Vector2.ZERO) as Vector2, float(sc.get("carrier_stun", 0.0)), "DUEL")
				if not bool(sc.get("carrier_protected", true)) and _ball.owner_player == ca_s:
					ca_s.pickup_block_timer = maxf(ca_s.pickup_block_timer, 0.32)
					_ball.release_owner()
					_ball.physics.apply_impulse(ch_s.facing_dir.normalized() * 115.0, 18.0, Vector3.ZERO, 0.0, cfg)

		"loose_contest":
			var contest: Dictionary = ev.get("contest", {}) as Dictionary
			var c_out: String = str(contest.get("outcome", "none"))
			if c_out == "contested_ricochet":
				var r_vel: Vector2 = contest.get("ricochet_velocity", Vector2.RIGHT * 160.0) as Vector2
				var r_vz: float = float(contest.get("ricochet_vz", 60.0))
				_ball.physics.apply_impulse(r_vel, r_vz, Vector3.ZERO, 0.0, cfg)
				_ball.control.contest_lock_timer = 0.16
				var ca_c: MatchFootballer = contest.get("contestant_a", null) as MatchFootballer
				var ru: MatchFootballer = contest.get("runner_up", null) as MatchFootballer
				var r_stun: float = float(contest.get("recovery_stun", 0.18))
				if ca_c != null and is_instance_valid(ca_c):
					ca_c.stun_timer = maxf(ca_c.stun_timer, r_stun * 0.85)
					ca_c.trigger_action_feedback("CONTEST", 0.28)
				if ru != null and is_instance_valid(ru):
					ru.stun_timer = maxf(ru.stun_timer, r_stun)
					ru.trigger_action_feedback("CONTEST", 0.28)
				AudioManager.play_sfx("tackle", -4.0)
			elif c_out == "winner":
				var winner: MatchFootballer = contest.get("winner", null) as MatchFootballer
				if winner != null and is_instance_valid(winner):
					var outcome_tr: Dictionary = _ball.try_interact_player(winner)
					if str(outcome_tr.get("action", "none")) != "none":
						var runner: MatchFootballer = contest.get("runner_up", null) as MatchFootballer
						var l_rec: float = float(contest.get("loser_recovery", 0.0))
						if runner != null and is_instance_valid(runner) and l_rec > 0.0:
							runner.stun_timer = maxf(runner.stun_timer, l_rec)
							runner.trigger_action_feedback("CONTEST", 0.26)
							winner.trigger_action_feedback("CONTEST", 0.26)


func _step_player_control(delta: float) -> void:
	var move_vec: Vector2 = _match_input.get_move_vector()
	var sw_req: bool = _match_input.consume_switch()
	var live_ok: bool = _rules_system.is_live_action_allowed()
	var res: Dictionary = _control_manager.step_live(
		delta, _home_players, _ball.global_position, _ball.velocity, _ball.owner_player,
		move_vec, sw_req, live_ok, _ai_controller
	)
	if bool(res.get("switched", false)) or _user_player != _control_manager.controlled_player:
		_sync_controlled_player_state()


func _sync_controlled_player_state() -> void:
	_user_player = _control_manager.controlled_player as MatchFootballer
	if _match_camera != null:
		_match_camera.set_targets(_user_player, _ball)
	if _control_hud != null:
		_control_hud.update_from_state(_control_manager.get_hud_state())


func _step_user_player(delta: float) -> void:
	if _control_manager.is_spectator_mode or _user_player == null or not is_instance_valid(_user_player) or _user_player.is_dismissed:
		_update_pass_target_indicator(false, Vector2.ZERO)
		return
	if not _rules_system.is_live_action_allowed():
		return

	var move_vec: Vector2 = _match_input.get_move_vector()
	var sprinting: bool = _match_input.is_sprinting()
	var has_ball: bool = (_ball.owner_player == _user_player)
	var shielding: bool = has_ball and _match_input.is_shielding() and not _match_input.is_charging_shoot()
	_user_player.charge_display_ratio = _match_input.get_active_charge_ratio()

	_user_player.step_movement(move_vec, sprinting, has_ball, delta, shielding)
	_user_player.try_pickup_ball(_ball)

	# Re-evaluate possession after pickup check
	has_ball = (_ball.owner_player == _user_player)
	_update_pass_target_indicator(has_ball, move_vec)

	if _match_input.consume_shoot():
		var shot_charge: float = _match_input.get_last_shoot_charge()
		var want_finesse: bool = _match_input.is_finesse_modifier()
		if has_ball:
			_user_player.perform_shoot(_ball, move_vec, -1, _away_players, shot_charge, sprinting, want_finesse)
		else:
			# Attempt first-time shot on reachable loose ball; otherwise tackle
			if not _user_player.perform_shoot(_ball, move_vec, BallTrajectory.KickType.FIRST_TIME_SHOT, _away_players, shot_charge, sprinting, want_finesse):
				_user_player.perform_tackle(_ball, _all_players, sprinting, move_vec)

	if _match_input.consume_pass():
		var pass_charge: float = _match_input.get_last_pass_charge()
		_user_player.perform_pass(_ball, _home_players, move_vec, -1, _away_players, pass_charge, sprinting)

	if _match_input.consume_tackle():
		if not has_ball:
			_user_player.perform_tackle(_ball, _all_players, sprinting, move_vec)


func _update_pass_target_indicator(user_has_ball: bool, move_vec: Vector2) -> void:
	var best_mate: MatchFootballer = null
	if user_has_ball and _user_player != null:
		best_mate = _user_player.find_best_pass_target(_home_players, move_vec)
	for mate in _home_players:
		if is_instance_valid(mate) and not mate.is_user_controlled:
			mate.set_pass_target_highlight(mate == best_mate)


func _update_live_player_hud() -> void:
	var stats: MatchStats = MatchManager.current_stats
	if stats != null:
		if (
			stats.goals != _hud_last_goals
			or stats.assists != _hud_last_assists
			or stats.shots != _hud_last_shots
			or stats.successful_passes != _hud_last_spasses
			or stats.passes != _hud_last_passes
			or stats.tackles != _hud_last_tackles
			or home_formation_id != _hud_last_form
		):
			_hud_last_goals = stats.goals
			_hud_last_assists = stats.assists
			_hud_last_shots = stats.shots
			_hud_last_spasses = stats.successful_passes
			_hud_last_passes = stats.passes
			_hud_last_tackles = stats.tackles
			_hud_last_form = home_formation_id
			_player_stats_label.text = "[%s]  G:%d  A:%d  S:%d  P:%d/%d  T:%d" % [
				home_formation_id,
				stats.goals, stats.assists, stats.shots,
				stats.successful_passes, stats.passes, stats.tackles
			]

	if _user_player != null and is_instance_valid(_user_player):
		var cur_sta: float = _user_player.match_stamina
		if absf(cur_sta - _hud_last_stamina) >= 0.25:
			_hud_last_stamina = cur_sta
			_stamina_bar.value = cur_sta
		var tier: int = 0 if cur_sta <= 20.0 else (1 if cur_sta <= 50.0 else 2)
		if tier != _hud_last_stamina_tier:
			_hud_last_stamina_tier = tier
			if tier == 0:
				_stamina_bar.modulate = Color(0.95, 0.35, 0.35)
			elif tier == 1:
				_stamina_bar.modulate = Color(0.98, 0.80, 0.28)
			else:
				_stamina_bar.modulate = Color(0.24, 0.90, 0.54)
	elif _hud_last_stamina_tier != 3:
		_hud_last_stamina = 0.0
		_hud_last_stamina_tier = 3
		_stamina_bar.value = 0.0
		_stamina_bar.modulate = Color(0.60, 0.65, 0.72)

	if _control_hud != null and _control_manager != null:
		var ctrl_p: Node = _control_manager.controlled_player
		var ctrl_spec: bool = _control_manager.is_spectator_mode
		var ctrl_sw: int = _control_manager.switch_count
		var ctrl_aim: bool = _control_manager.set_piece_aim_active
		var ctrl_sp: String = _control_manager.active_set_piece_type
		if (
			ctrl_p != _hud_last_ctrl_player
			or ctrl_spec != _hud_last_ctrl_spec
			or ctrl_sw != _hud_last_ctrl_sw
			or ctrl_aim != _hud_last_ctrl_aim
			or ctrl_sp != _hud_last_ctrl_sp_type
		):
			_hud_last_ctrl_player = ctrl_p
			_hud_last_ctrl_spec = ctrl_spec
			_hud_last_ctrl_sw = ctrl_sw
			_hud_last_ctrl_aim = ctrl_aim
			_hud_last_ctrl_sp_type = ctrl_sp
			_control_hud.update_from_state(_control_manager.get_hud_state())


func _show_banner(title: String, subtitle: String, duration: float) -> void:
	_banner_title.text = title
	_banner_sub.text = subtitle
	_banner_panel.visible = true
	_phase_timer = duration


func _on_phase_timer_finished() -> void:
	_banner_panel.visible = false
	if _pending_full_time_transition:
		GameManager.go_to_match_summary()
		return

	if MatchManager.state == MatchManager.MatchState.KICKOFF:
		_rules_system.transition_to(MatchRulesSystem.FlowState.LIVE, "kickoff_start")
		MatchManager.set_state(MatchManager.MatchState.PLAYING)
		_ball.is_active = true
	elif MatchManager.state == MatchManager.MatchState.HALF_TIME:
		_reset_positions_for_kickoff()
		_rules_system.transition_to(MatchRulesSystem.FlowState.KICKOFF, "second_half_kickoff")
		_rules_system.transition_to(MatchRulesSystem.FlowState.LIVE, "second_half_live")
		MatchManager.set_state(MatchManager.MatchState.PLAYING)
		_ball.is_active = true
		AudioManager.play_sfx("whistle")
	elif MatchManager.state == MatchManager.MatchState.GOAL_CELEBRATION:
		_reset_positions_for_kickoff()
		if _rules_system.state != MatchRulesSystem.FlowState.KICKOFF:
			_rules_system.transition_to(MatchRulesSystem.FlowState.KICKOFF, "post_goal_kickoff")
		_rules_system.transition_to(MatchRulesSystem.FlowState.LIVE, "post_goal_live")
		MatchManager.set_state(MatchManager.MatchState.PLAYING)
		_ball.is_active = true
		AudioManager.play_sfx("whistle")


func _on_ball_goal_entered(scored_by_home: bool) -> void:
	if MatchManager.state != MatchManager.MatchState.PLAYING:
		return
	# Law 13: An indirect free kick cannot score directly without a second player touching the ball
	if _restart_controller.indirect_touch_required:
		var def_team: int = 1 if scored_by_home else 0
		_restart_controller.indirect_touch_required = false
		_enter_set_piece_stoppage("goal_kick", def_team, PitchGeometry.get_own_goal_center(1 if def_team == 0 else -1), "GOAL KICK", "Indirect free kick entered without second touch")
		return
	_ball.is_active = false
	_offside_system.reset()
	_rules_system.transition_to(MatchRulesSystem.FlowState.STOPPAGE, "goal_scored")
	var info: Dictionary = _ball.get_goal_scorer_info(scored_by_home)
	var scorer_name: String = str(info.get("scorer_name", "Striker"))
	var assister_name: String = str(info.get("assister_name", ""))

	MatchManager.record_goal(
		scored_by_home,
		scorer_name,
		bool(info.get("scorer_is_user", false)),
		assister_name,
		bool(info.get("assister_is_user", false))
	)

	_presentation.begin_goal_celebration(scored_by_home, _ball.last_touch_player, _all_players, 1.9, _referee_anim)
	var title: String = "GOAL! %s" % _home_name_label.text if scored_by_home else "GOAL! %s" % _away_name_label.text
	var sub: String = "Scored by %s" % scorer_name
	if not assister_name.is_empty():
		sub += "  (Assist: %s)" % assister_name
	_show_banner(title, sub, 2.0)


func _on_score_changed(home_score: int, away_score: int) -> void:
	_score_label.text = "%d  -  %d" % [home_score, away_score]
	_update_live_player_hud()


func _on_time_updated(display_minute: int, _remaining: float) -> void:
	_clock_label.text = "%02d'" % display_minute


func _on_match_finished(stats: MatchStats) -> void:
	_ball.is_active = false
	_restart_controller.reset()
	_offside_system.reset()
	_rules_system.transition_to(MatchRulesSystem.FlowState.FULL_TIME, "full_time")
	_presentation.on_full_time(_referee_anim)
	_update_pass_target_indicator(false, Vector2.ZERO)
	_update_live_player_hud()
	_pending_full_time_transition = true
	_show_banner(
		"FULL TIME!",
		"%s %d - %d %s" % [stats.home_short_name, stats.player_team_score, stats.opponent_team_score, stats.away_short_name],
		1.8
	)


func _on_half_time_reached() -> void:
	_ball.is_active = false
	_restart_controller.reset()
	_offside_system.reset()
	_rules_system.transition_to(MatchRulesSystem.FlowState.HALF_TIME, "half_time")
	_presentation.on_half_time(_referee_anim)
	var stats: MatchStats = MatchManager.current_stats
	var sub: String = "45' — First half complete"
	if stats != null:
		sub = "%s %d - %d %s" % [stats.home_short_name, stats.player_team_score, stats.opponent_team_score, stats.away_short_name]
	_show_banner("HALF TIME!", sub, _referee_config.half_time_duration)


func _on_ball_pass_launched(passer: Node, ball_pos: Vector2, _kick_type: int) -> void:
	if not _rules_system.is_live_action_allowed() or passer == null or not is_instance_valid(passer):
		return
	var team: int = int(passer.get("team_id"))
	var mates: Array = _home_players if team == 0 else _away_players
	var opps: Array = _away_players if team == 0 else _home_players
	var atk_dir: int = 1 if team == 0 else -1
	_offside_system.record_pass_snapshot(passer, ball_pos, mates, opps, atk_dir, _referee_config, _just_restarted_exempt_offside)
	_just_restarted_exempt_offside = false
	if team == _control_manager.user_team_id:
		var pass_sw: Dictionary = _control_manager.on_pass_launched(
			passer, _home_players, ball_pos, _ball.velocity, _rules_system.is_live_action_allowed(), _ai_controller
		)
		if bool(pass_sw.get("switched", false)):
			_sync_controlled_player_state()


func _on_ball_trapped(player: Node, _quality: float) -> void:
	_restart_controller.notify_ball_touch(player)


func _on_ball_out_of_play(boundary_side: String, cross_pos: Vector2, last_touch: Node) -> void:
	if MatchManager.state != MatchManager.MatchState.PLAYING or not _rules_system.is_live_action_allowed():
		return
	if _restart_controller.is_waiting_restart:
		return
	var last_team: int = int(last_touch.get("team_id")) if (last_touch != null and is_instance_valid(last_touch)) else 0
	var info: Dictionary = MatchRulesSystem.classify_boundary_out_of_play(boundary_side, cross_pos, last_team)
	var r_type: String = str(info.get("restart_type", "none"))
	if r_type == "none":
		return
	var awarded: int = int(info.get("awarded_team_id", 0))
	var spot: Vector2 = info.get("spot", PitchGeometry.CENTER_SPOT) as Vector2
	var team_lbl: String = _home_name_label.text if awarded == 0 else _away_name_label.text
	var title: String = r_type.replace("_", " ").to_upper()
	_enter_set_piece_stoppage(r_type, awarded, spot, title, "Awarded to %s" % team_lbl)


func _on_player_tackle_evaluated(
	challenger: MatchFootballer,
	victim: MatchFootballer,
	tackle_result: Dictionary,
	is_slide: bool
) -> void:
	if MatchManager.state != MatchManager.MatchState.PLAYING or not _rules_system.is_live_action_allowed():
		return
	var sub_ev: Dictionary = _referee_system.submit_tackle_challenge(
		challenger, victim, tackle_result, _ball.global_position, _ball.owner_player, is_slide, _referee_config
	)
	if str(sub_ev.get("event", "")) == "advantage_played":
		_presentation.on_advantage_played(int(sub_ev.get("advantage_team_id", 0)), _referee_anim)


func _step_referee_and_offside(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	# 1. Offside active-involvement check (zero allocations when no attackers were flagged)
	if _offside_system.has_flagged_players():
		var opps: Array = _away_players if _offside_system.passer_team_id == 0 else _home_players
		var off_ev: Dictionary = _offside_system.evaluate_active_involvement(
			_ball.global_position, _ball.owner_player, _ball.last_touch_player, opps, _referee_config
		)
		if bool(off_ev.get("is_offside", false)):
			_referee_system.record_whistle("offside")
			var awarded: int = int(off_ev.get("awarded_team_id", 0))
			var spot: Vector2 = off_ev.get("restart_spot", _ball.global_position) as Vector2
			var offender: Node = off_ev.get("offender", null) as Node
			var off_name: String = str(offender.get("display_name")) if (offender != null and is_instance_valid(offender)) else "Attacker"
			_enter_set_piece_stoppage("indirect_free_kick", awarded, spot, "OFFSIDE!", "%s caught offside — Indirect Free Kick" % off_name)
			_last_referee_usec = Time.get_ticks_usec() - t0
			return

	# 2. Referee decision delay & advantage rule stepping
	var ref_ev: Dictionary = _referee_system.step(delta, _ball.global_position, _ball.owner_player, _attack_dirs_map, _referee_config)
	if str(ref_ev.get("event", "none")) == "whistle_foul":
		_handle_foul_whistle(ref_ev)

	_last_referee_usec = Time.get_ticks_usec() - t0


func _handle_foul_whistle(ref_ev: Dictionary) -> void:
	_rules_system.transition_to(MatchRulesSystem.FlowState.FOUL, "referee_foul_whistle")
	var card_ev: Dictionary = ref_ev.get("card", {}) as Dictionary
	var card_kind: String = str(card_ev.get("card", "none"))
	var dismissed: bool = bool(card_ev.get("dismissed", false))
	var offender: Node = card_ev.get("player", null) as Node
	if offender == null:
		var foul_info: Dictionary = ref_ev.get("foul", {}) as Dictionary
		offender = foul_info.get("offender", null) as Node

	var r_type: String = str(ref_ev.get("restart_type", "direct_free_kick"))
	if offender != null and is_instance_valid(offender) and offender.get("is_career_pro") == true:
		MatchManager.record_foul(true, card_kind, r_type == "penalty" or card_kind == "direct_red")

	if dismissed and offender != null and is_instance_valid(offender):
		_referee_system.apply_player_dismissal(offender, _all_players, _home_players, _away_players)
		_control_manager.handle_player_dismissed(
			offender, _home_players, _ball.global_position, _ball.velocity, _ball.owner_player, _ai_controller
		)
		_sync_controlled_player_state()
		_presentation.on_player_dismissed(offender, _referee_anim)
	_presentation.on_foul_event(ref_ev, _referee_anim)

	var awarded: int = int(ref_ev.get("awarded_team_id", 0))
	var spot: Vector2 = ref_ev.get("spot", PitchGeometry.CENTER_SPOT) as Vector2
	var title: String = "PENALTY KICK!" if r_type == "penalty" else "FOUL — FREE KICK"
	var sub: String = "Awarded to %s" % (_home_name_label.text if awarded == 0 else _away_name_label.text)
	if card_kind == "direct_red":
		title = "RED CARD! DISMISSED"
		sub = "%s sent off (%s)" % [str(card_ev.get("player_name", "Player")), r_type.replace("_", " ").to_upper()]
	elif card_kind == "second_yellow_red":
		title = "2ND YELLOW — RED CARD!"
		sub = "%s dismissed (%s)" % [str(card_ev.get("player_name", "Player")), r_type.replace("_", " ").to_upper()]
	elif card_kind == "yellow":
		title = "YELLOW CARD!"
		sub = "%s booked — %s" % [str(card_ev.get("player_name", "Player")), r_type.replace("_", " ").to_upper()]

	_enter_set_piece_stoppage(r_type, awarded, spot, title, sub)


func _enter_set_piece_stoppage(
	restart_type: String,
	awarded_team_id: int,
	spot: Vector2,
	banner_title: String,
	banner_sub: String
) -> void:
	_offside_system.reset()
	_referee_system.record_whistle(restart_type)
	AudioManager.play_sfx("whistle")
	MatchManager.set_state(MatchManager.MatchState.SET_PIECE)
	var setup: Dictionary = _restart_controller.begin_restart(
		restart_type, awarded_team_id, spot, _home_players, _away_players, _ball, _rules_system, _ai_controller, _referee_config
	)
	_control_manager.begin_set_piece_control(
		restart_type,
		awarded_team_id,
		setup.get("taker", null) as Node,
		setup.get("aim_dir", Vector2.RIGHT) as Vector2,
		_home_players,
		_ai_controller
	)
	_sync_controlled_player_state()
	_banner_title.text = banner_title
	_banner_sub.text = banner_sub
	_banner_panel.visible = true
	if _match_camera != null:
		_match_camera.snap_to_focus()


func get_rules_system() -> MatchRulesSystem:
	return _rules_system


func get_referee_system() -> RefereeSystem:
	return _referee_system


func get_offside_system() -> OffsideSystem:
	return _offside_system


func get_restart_controller() -> MatchRestartController:
	return _restart_controller


func get_last_referee_usec() -> int:
	return _last_referee_usec


func get_control_manager() -> PlayerControlManager:
	return _control_manager


func get_control_hud() -> PlayerControlHUD:
	return _control_hud


func get_last_control_usec() -> int:
	return _control_manager.last_step_usec if _control_manager != null else 0


func is_spectator_mode() -> bool:
	return _control_manager.is_spectator_mode if _control_manager != null else false


func get_presentation_manager() -> MatchPresentationManager:
	return _presentation


func get_referee_animator() -> RefereeAnimationController:
	return _referee_anim


func get_last_presentation_usec() -> int:
	return _presentation.last_step_usec if _presentation != null else 0


func _on_user_pass_requested(requester: MatchFootballer) -> void:
	_ai_controller.notify_pass_request(requester)


func _on_cam_toggle_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_match_camera.toggle_mode()


func _on_camera_mode_changed(_new_mode: int) -> void:
	_refresh_camera_button_label()


func _refresh_camera_button_label() -> void:
	if _cam_toggle_btn != null and _match_camera != null:
		_cam_toggle_btn.text = "CAM: %s" % _match_camera.get_mode_label()


func _on_touch_toggle_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_touch_controls.visible = not _touch_controls.visible


func _toggle_pause() -> void:
	if MatchManager.state == MatchManager.MatchState.FULL_TIME:
		return
	_is_paused = not _is_paused
	_pause_overlay.visible = _is_paused
	AudioManager.play_sfx("ui_click")


func _on_end_match_early_pressed() -> void:
	_is_paused = false
	_pause_overlay.visible = false
	MatchManager.finish_match()


func get_active_player_count() -> int:
	return _all_players.size()


func get_camera() -> MatchCamera:
	return _match_camera


func get_minimap() -> TacticalMinimap:
	return _tactical_minimap


func get_ball() -> MatchBall:
	return _ball


func get_last_movement_total_usec() -> int:
	var total: int = 0
	for p in _all_players:
		if is_instance_valid(p):
			total += p.get_last_movement_usec()
	return total


func get_last_ai_usec() -> int:
	return _ai_controller.last_step_usec if _ai_controller != null else 0


func get_last_team_ai_usec() -> int:
	return _ai_controller.last_team_ai_usec if _ai_controller != null else 0


func get_last_individual_ai_usec() -> int:
	return _ai_controller.last_individual_ai_usec if _ai_controller != null else 0


func get_last_gk_ai_usec() -> int:
	return _ai_controller.last_gk_ai_usec if _ai_controller != null else 0


func get_ai_controller() -> MatchAIController:
	return _ai_controller


func get_action_system() -> FootballActionSystem:
	return _action_system


func get_last_action_step_usec() -> int:
	return _action_system.last_step_usec if _action_system != null else 0
