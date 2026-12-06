class_name PlayerControlManager
extends RefCounted

## Phase 8 Authoritative Unified Player Control Manager.
## Coordinates PlayerSelectionSystem, PlayerSwitchingSystem, and PlayerControlResolver
## across live play, set pieces, Career Pro red-card dismissals, and Spectator Mode.
## Pure, deterministic, autoload-free.

var config: PlayerControlConfig = PlayerControlConfig.new()
var selection: PlayerSelectionSystem = PlayerSelectionSystem.new()
var switching: PlayerSwitchingSystem = PlayerSwitchingSystem.new()
var resolver: PlayerControlResolver = PlayerControlResolver.new()

var user_team_id: int = 0
var controlled_player: Node = null
var career_pro_player: Node = null
var is_spectator_mode: bool = false
var spectator_reason: String = ""

var switch_count: int = 0
var manual_switch_count: int = 0
var auto_switch_count: int = 0
var last_switch_reason: String = "initial"

var set_piece_aim_active: bool = false
var active_set_piece_type: String = ""
var set_piece_aim_dir: Vector2 = Vector2.RIGHT
var _set_piece_base_aim: Vector2 = Vector2.RIGHT

var last_step_usec: int = 0


func reset() -> void:
	selection.reset()
	switching.reset()
	controlled_player = null
	career_pro_player = null
	is_spectator_mode = false
	spectator_reason = ""
	switch_count = 0
	manual_switch_count = 0
	auto_switch_count = 0
	last_switch_reason = "initial"
	set_piece_aim_active = false
	active_set_piece_type = ""
	set_piece_aim_dir = Vector2.RIGHT
	_set_piece_base_aim = Vector2.RIGHT
	last_step_usec = 0


func invalidate_roster_cache() -> void:
	selection.invalidate_cache()


func initialize(
	team_players: Array,
	p_career_pro: Node,
	p_team_id: int = 0,
	ai_controller: Node = null
) -> Node:
	reset()
	user_team_id = p_team_id
	career_pro_player = p_career_pro
	selection.get_eligible_players(team_players, user_team_id, true)

	var initial: Node = selection.select_initial_player(team_players, user_team_id, career_pro_player)
	if initial != null:
		resolver.assign_control(team_players, null, initial, ai_controller, 0.0)
		controlled_player = initial
		is_spectator_mode = false
		spectator_reason = ""
		last_switch_reason = "initial"
	else:
		resolver.assign_control(team_players, null, null, ai_controller, 0.0)
		controlled_player = null
		is_spectator_mode = true
		spectator_reason = "No eligible teammates available"
		last_switch_reason = "spectator_mode"
	return controlled_player


func step_live(
	delta: float,
	team_players: Array,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_owner: Node,
	input_dir: Vector2,
	switch_requested: bool,
	is_live_allowed: bool,
	ai_controller: Node = null
) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	switching.step_timers(delta)

	if is_spectator_mode:
		last_step_usec = Time.get_ticks_usec() - t0
		return {"switched": false, "player": null, "reason": "spectator_mode", "is_spectator_mode": true}

	# Safety check: if controlled player became null/invalid/dismissed outside dismissal hook, recover cleanly
	if controlled_player != null and not PlayerSelectionSystem.is_player_eligible(controlled_player, user_team_id, true):
		var rec: Dictionary = handle_player_dismissed(controlled_player, team_players, ball_pos, ball_vel, ball_owner, ai_controller)
		last_step_usec = Time.get_ticks_usec() - t0
		return rec

	var switched: bool = false
	var reason: String = "none"

	if switch_requested:
		var m_res: Dictionary = switching.request_manual_switch(
			selection, team_players, user_team_id, controlled_player,
			input_dir, ball_pos, ball_vel, ball_owner, is_live_allowed, config
		)
		reason = str(m_res.get("reason", "none"))
		if bool(m_res.get("switched", false)):
			var target: Node = m_res.get("target", null) as Node
			_commit_switch(team_players, target, reason, true, ai_controller)
			switched = true
	else:
		var atk_dir: int = 1 if user_team_id == 0 else -1
		var own_goal: Vector2 = PitchGeometry.get_own_goal_center(atk_dir)
		var a_res: Dictionary = switching.evaluate_auto_switch(
			selection, team_players, user_team_id, controlled_player,
			ball_pos, ball_vel, ball_owner, own_goal, is_live_allowed, config, input_dir
		)
		reason = str(a_res.get("reason", "none"))
		if bool(a_res.get("switched", false)):
			var target_a: Node = a_res.get("target", null) as Node
			_commit_switch(team_players, target_a, reason, false, ai_controller)
			switched = true
		elif reason == "no_eligible_player":
			_enter_spectator_mode(team_players, "No eligible teammates remaining", ai_controller)

	last_step_usec = Time.get_ticks_usec() - t0
	return {
		"switched": switched,
		"player": controlled_player,
		"reason": reason,
		"is_spectator_mode": is_spectator_mode
	}


func on_pass_launched(
	passer: Node,
	team_players: Array,
	ball_pos: Vector2,
	ball_vel: Vector2,
	is_live_allowed: bool,
	ai_controller: Node = null
) -> Dictionary:
	if is_spectator_mode or not is_live_allowed:
		return {"switched": false, "player": controlled_player, "reason": "blocked"}
	var res: Dictionary = switching.evaluate_pass_auto_switch(
		selection, team_players, user_team_id, controlled_player, passer, ball_pos, ball_vel, is_live_allowed, config
	)
	if bool(res.get("switched", false)):
		var receiver: Node = res.get("target", null) as Node
		_commit_switch(team_players, receiver, str(res.get("reason", "auto_pass_receiver")), false, ai_controller)
		return {"switched": true, "player": controlled_player, "reason": last_switch_reason}
	return {"switched": false, "player": controlled_player, "reason": str(res.get("reason", "none"))}


func handle_player_dismissed(
	dismissed_player: Node,
	team_players: Array,
	ball_pos: Vector2,
	ball_vel: Vector2,
	ball_owner: Node,
	ai_controller: Node = null
) -> Dictionary:
	selection.invalidate_cache()
	var eligible: Array = selection.get_eligible_players(team_players, user_team_id, true)

	if dismissed_player == controlled_player or controlled_player == null or not PlayerSelectionSystem.is_player_eligible(controlled_player, user_team_id, true):
		var old_p: Node = controlled_player
		if eligible.is_empty():
			_enter_spectator_mode(team_players, "All eligible players dismissed — Match Watch", ai_controller)
			return {
				"switched": true,
				"player": null,
				"previous": old_p,
				"reason": "spectator_mode",
				"is_spectator_mode": true
			}

		var replacement: Node = selection.select_nearest_to_ball(
			team_players, user_team_id, dismissed_player, ball_pos, ball_vel, ball_owner, false, config, true
		)
		if replacement == null:
			replacement = eligible[0] as Node

		var reason_tag: String = "career_pro_dismissed_handoff" if dismissed_player == career_pro_player else "dismissal_handoff"
		_commit_switch(team_players, replacement, reason_tag, false, ai_controller)
		return {
			"switched": true,
			"player": controlled_player,
			"previous": old_p,
			"reason": reason_tag,
			"is_spectator_mode": false
		}

	return {
		"switched": false,
		"player": controlled_player,
		"reason": "other_player_dismissed",
		"is_spectator_mode": is_spectator_mode
	}


func begin_set_piece_control(
	restart_type: String,
	awarded_team_id: int,
	taker: Node,
	default_aim_dir: Vector2,
	team_players: Array,
	ai_controller: Node = null
) -> Dictionary:
	active_set_piece_type = restart_type
	var safe_aim: Vector2 = default_aim_dir.normalized() if default_aim_dir.length_squared() > 0.001 else Vector2(1.0 if user_team_id == 0 else -1.0, 0.0)
	_set_piece_base_aim = safe_aim
	set_piece_aim_dir = safe_aim

	if is_spectator_mode:
		set_piece_aim_active = false
		return {"user_controls_restart": false, "taker": null}

	if awarded_team_id == user_team_id and PlayerSelectionSystem.is_player_eligible(taker, user_team_id, true):
		if taker != controlled_player:
			_commit_switch(team_players, taker, "set_piece_taker", false, ai_controller)
		set_piece_aim_active = true
		_sync_taker_aim_visual(controlled_player, true, set_piece_aim_dir)
		return {"user_controls_restart": true, "taker": controlled_player, "aim_dir": set_piece_aim_dir}

	set_piece_aim_active = false
	_sync_taker_aim_visual(controlled_player, false, set_piece_aim_dir)
	return {"user_controls_restart": false, "taker": taker}


func step_set_piece_control(
	delta: float,
	restart_type: String,
	awarded_team_id: int,
	move_vec: Vector2,
	switch_requested: bool,
	team_players: Array,
	home_players: Array,
	away_players: Array,
	restart_controller: MatchRestartController,
	ai_controller: Node = null
) -> Dictionary:
	switching.step_timers(delta)
	if is_spectator_mode or awarded_team_id != user_team_id or restart_controller == null:
		return {"taker_changed": false, "aim_changed": false, "aim_dir": set_piece_aim_dir}

	var taker_changed: bool = false
	var aim_changed: bool = false

	# 1. Taker cycling (allowed on user team's free kicks, penalties, corners, throw-ins)
	if switch_requested and switching.manual_cooldown_timer <= 0.0 and restart_type != "goal_kick":
		var next_taker: Node = selection.select_next_set_piece_taker(team_players, user_team_id, controlled_player, restart_type)
		if next_taker != null and next_taker != controlled_player:
			_sync_taker_aim_visual(controlled_player, false, set_piece_aim_dir)
			if restart_controller.set_active_taker(next_taker, home_players, away_players):
				_commit_switch(team_players, next_taker, "set_piece_taker_cycle", true, ai_controller)
				switching.manual_cooldown_timer = config.manual_switch_cooldown
				taker_changed = true

	# 2. Interactive directional aiming (WASD/Arrows or Android VirtualJoystick)
	if set_piece_aim_active and move_vec.length_squared() > 0.04:
		var dt: float = clampf(delta, 0.0, 0.1)
		if restart_type == "penalty":
			# Steer smoothly up/down within realistic penalty cone toward goal
			var max_rad: float = deg_to_rad(config.penalty_max_aim_angle_deg)
			var base_ang: float = _set_piece_base_aim.angle()
			var target_offset: float = clampf(move_vec.y, -1.0, 1.0) * max_rad * (1.0 if _set_piece_base_aim.x >= 0.0 else -1.0)
			var cur_offset: float = angle_difference(base_ang, set_piece_aim_dir.angle())
			var next_offset: float = clampf(move_toward(cur_offset, target_offset, config.set_piece_aim_turn_speed * dt), -max_rad, max_rad)
			set_piece_aim_dir = Vector2.from_angle(base_ang + next_offset).normalized()
			aim_changed = true
		else:
			var target_dir: Vector2 = move_vec.normalized()
			var cur_ang: float = set_piece_aim_dir.angle()
			var tgt_ang: float = target_dir.angle()
			var diff: float = angle_difference(cur_ang, tgt_ang)
			var max_step: float = config.set_piece_aim_turn_speed * 2.2 * dt
			var next_ang: float = cur_ang + clampf(diff, -max_step, max_step)
			set_piece_aim_dir = Vector2.from_angle(next_ang).normalized()
			aim_changed = true

		if aim_changed:
			restart_controller.set_active_aim_dir(set_piece_aim_dir)

	_sync_taker_aim_visual(controlled_player, set_piece_aim_active, set_piece_aim_dir)
	return {"taker_changed": taker_changed, "aim_changed": aim_changed, "aim_dir": set_piece_aim_dir, "taker": controlled_player}


func end_set_piece_control() -> void:
	set_piece_aim_active = false
	active_set_piece_type = ""
	_sync_taker_aim_visual(controlled_player, false, set_piece_aim_dir)


func _commit_switch(
	team_players: Array,
	target: Node,
	reason: String,
	is_manual: bool,
	ai_controller: Node
) -> void:
	var prev: Node = controlled_player
	resolver.assign_control(team_players, prev, target, ai_controller, config.switch_feedback_duration)
	controlled_player = target
	is_spectator_mode = (controlled_player == null)
	last_switch_reason = reason
	if prev != target:
		switch_count += 1
		if is_manual:
			manual_switch_count += 1
		else:
			auto_switch_count += 1


func _enter_spectator_mode(team_players: Array, reason_text: String, ai_controller: Node) -> void:
	var prev: Node = controlled_player
	resolver.assign_control(team_players, prev, null, ai_controller, 0.0)
	controlled_player = null
	is_spectator_mode = true
	spectator_reason = reason_text
	set_piece_aim_active = false
	last_switch_reason = "spectator_mode"


func _sync_taker_aim_visual(player: Node, active: bool, aim_dir: Vector2) -> void:
	if player == null or not is_instance_valid(player):
		return
	if player.has_method("set_set_piece_aim"):
		player.call("set_set_piece_aim", active, aim_dir)


func get_hud_state() -> Dictionary:
	if is_spectator_mode or controlled_player == null or not is_instance_valid(controlled_player):
		return {
			"is_spectator_mode": true,
			"spectator_reason": spectator_reason if not spectator_reason.is_empty() else "MATCH WATCH",
			"player_name": "SPECTATOR",
			"position_code": "OBS",
			"role_tag": "OBS",
			"shirt_number": 0,
			"is_career_pro": false,
			"is_goalkeeper": false,
			"last_switch_reason": last_switch_reason,
			"switch_count": switch_count,
			"set_piece_aim_active": false,
			"active_set_piece_type": active_set_piece_type,
			"stamina": 0.0
		}

	return {
		"is_spectator_mode": false,
		"spectator_reason": "",
		"player_name": str(controlled_player.get("display_name")),
		"position_code": str(controlled_player.get("position_code")),
		"role_tag": str(controlled_player.get("role_tag")),
		"shirt_number": int(controlled_player.get("shirt_number")),
		"is_career_pro": controlled_player.get("is_career_pro") == true,
		"is_goalkeeper": controlled_player.get("is_goalkeeper") == true,
		"last_switch_reason": last_switch_reason,
		"switch_count": switch_count,
		"set_piece_aim_active": set_piece_aim_active,
		"active_set_piece_type": active_set_piece_type,
		"stamina": float(controlled_player.get("match_stamina")) if controlled_player.get("match_stamina") != null else 100.0
	}
