class_name MatchRestartController
extends RefCounted

## Phase 7 Single Controlled Match Restart Controller.
## Coordinates stoppages, legal ball & player setup via SetPieceSystem,
## Phase 5 TeamTacticalAI set-piece mode, Phase 6 GoalkeeperAI stoppage/penalty mode,
## restart execution via existing Phase 4 FootballActionSystem (zero duplicate kick physics),
## and clean transition back to LIVE play.

var active_setup: Dictionary = {}
var setup_timer: float = 0.0
var is_waiting_restart: bool = false
var indirect_touch_required: bool = false
var indirect_kicker_id: int = -1
var last_restart_type: String = ""
var completed_restarts: int = 0


func reset() -> void:
	active_setup.clear()
	setup_timer = 0.0
	is_waiting_restart = false
	indirect_touch_required = false
	indirect_kicker_id = -1
	last_restart_type = ""
	completed_restarts = 0


func get_active_restart_type() -> String:
	return str(active_setup.get("restart_type", "")) if is_waiting_restart else ""


func get_active_taker() -> Node2D:
	return active_setup.get("taker", null) as Node2D if is_waiting_restart else null


func get_active_awarded_team() -> int:
	return int(active_setup.get("awarded_team_id", -1)) if is_waiting_restart else -1


func get_active_aim_dir() -> Vector2:
	return active_setup.get("aim_dir", Vector2.RIGHT) as Vector2 if is_waiting_restart else Vector2.RIGHT


## Updates the active restart aim direction and rotates the taker smoothly to face it.
func set_active_aim_dir(aim_dir: Vector2) -> bool:
	if not is_waiting_restart or active_setup.is_empty():
		return false
	if aim_dir.length_squared() < 0.001:
		return false
	var n: Vector2 = aim_dir.normalized()
	active_setup["aim_dir"] = n
	var taker: Node2D = active_setup.get("taker", null) as Node2D
	if taker != null and is_instance_valid(taker):
		var mv: Variant = taker.get("movement")
		if mv is PlayerMovementComponent:
			(mv as PlayerMovementComponent).facing_dir = n
		elif taker.get("facing_dir") != null:
			taker.set("facing_dir", n)
	return true


## Swaps the active restart taker to another eligible teammate while maintaining legal
## restart positioning (keeps opponents outside minimum distance / penalty arc).
func set_active_taker(new_taker: Node2D, _home_players: Array = [], _away_players: Array = []) -> bool:
	if not is_waiting_restart or active_setup.is_empty():
		return false
	if new_taker == null or not is_instance_valid(new_taker):
		return false
	if new_taker.get("is_dismissed") == true or new_taker.get("is_substitute") == true:
		return false
	var awarded_team: int = int(active_setup.get("awarded_team_id", 0))
	if new_taker.get("team_id") != null and int(new_taker.get("team_id")) != awarded_team:
		return false

	var old_taker: Node2D = active_setup.get("taker", null) as Node2D
	if old_taker == new_taker:
		return true

	var ball_spot: Vector2 = active_setup.get("ball_spot", PitchGeometry.CENTER_SPOT) as Vector2
	var aim_dir: Vector2 = active_setup.get("aim_dir", Vector2(1.0 if awarded_team == 0 else -1.0, 0.0)) as Vector2
	var safe_aim: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2(1.0 if awarded_team == 0 else -1.0, 0.0)
	var restart_type: String = str(active_setup.get("restart_type", "direct_free_kick"))
	var stand_back: float = 38.0 if restart_type == "penalty" else 22.0

	var old_new_pos: Vector2 = new_taker.global_position
	var taker_spot: Vector2 = PitchGeometry.clamp_to_pitch(ball_spot - safe_aim * stand_back, 16.0)
	new_taker.global_position = taker_spot
	if new_taker.get("velocity") != null:
		new_taker.set("velocity", Vector2.ZERO)
	var mv_new: Variant = new_taker.get("movement")
	if mv_new is PlayerMovementComponent:
		(mv_new as PlayerMovementComponent).facing_dir = safe_aim
	elif new_taker.get("facing_dir") != null:
		new_taker.set("facing_dir", safe_aim)

	if old_taker != null and is_instance_valid(old_taker):
		old_taker.global_position = PitchGeometry.clamp_to_pitch(old_new_pos, 16.0)
		if old_taker.get("velocity") != null:
			old_taker.set("velocity", Vector2.ZERO)

	active_setup["taker"] = new_taker
	return true


## Enters a legal match stoppage & positions ball + all active players via SetPieceSystem.
func begin_restart(
	restart_type: String,
	awarded_team_id: int,
	spot: Vector2,
	home_players: Array,
	away_players: Array,
	ball: Node,
	rules: MatchRulesSystem,
	ai_controller: Node = null,
	config: RefereeConfig = null
) -> Dictionary:
	var cfg: RefereeConfig = config if config != null else RefereeConfig.new()
	var setup: Dictionary = SetPieceSystem.build_setup(
		restart_type, awarded_team_id, spot, home_players, away_players, cfg
	)
	var target_flow: int = int(setup.get("flow_state", MatchRulesSystem.FlowState.FREE_KICK))

	# Enforce legal transition path through MatchRulesSystem
	if rules != null and rules.state != target_flow:
		if rules.is_transition_legal(rules.state, target_flow):
			rules.transition_to(target_flow, "restart_" + restart_type)
		elif rules.is_transition_legal(rules.state, MatchRulesSystem.FlowState.STOPPAGE):
			rules.transition_to(MatchRulesSystem.FlowState.STOPPAGE, "stoppage_before_" + restart_type)
			rules.transition_to(target_flow, "restart_" + restart_type)

	# Pause ball cleanly and place on exact legal restart spot
	var ball_spot: Vector2 = setup.get("ball_spot", PitchGeometry.CENTER_SPOT) as Vector2
	if ball != null and is_instance_valid(ball):
		if ball.has_method("release_owner"):
			ball.call("release_owner")
		if ball is Node2D:
			(ball as Node2D).global_position = ball_spot
		if ball.get("physics") != null:
			var phys: BallPhysicsComponent = ball.get("physics") as BallPhysicsComponent
			if phys != null:
				phys.reset(ball_spot)
		if ball.get("is_active") != null:
			ball.set("is_active", false)
		if ball.get("is_goal_scored") != null:
			ball.set("is_goal_scored", false)
		if ball.get("last_kick_was_shot") != null:
			ball.set("last_kick_was_shot", false)
		if ball.get("pending_pass_sender") != null:
			ball.set("pending_pass_sender", null)

	# Position every active player legally and halt live momentum/dives/tackles
	var positions: Dictionary = setup.get("positions", {}) as Dictionary
	var facings: Dictionary = setup.get("facings", {}) as Dictionary
	for team_arr in [home_players, away_players]:
		for item in team_arr:
			var p: Node2D = item as Node2D
			if p == null or not is_instance_valid(p) or p.get("is_dismissed") == true:
				continue
			var pid: int = p.get_instance_id()
			if positions.has(pid):
				p.global_position = positions[pid] as Vector2
			if p.get("velocity") != null:
				p.set("velocity", Vector2.ZERO)
			var face_v: Vector2 = facings.get(pid, Vector2(float(p.get("attack_direction")), 0.0)) as Vector2
			var mv: Variant = p.get("movement")
			if mv is PlayerMovementComponent:
				(mv as PlayerMovementComponent).reset(face_v, float(p.get("match_stamina")) if p.get("match_stamina") != null else 100.0)
			elif p.get("facing_dir") != null:
				p.set("facing_dir", face_v)
			if p.get("is_diving") != null:
				p.set("is_diving", false)
				p.set("dive_timer", 0.0)
				p.set("dive_recovery_timer", 0.0)
			if p.get("is_sliding") != null:
				p.set("is_sliding", false)
				p.set("slide_timer", 0.0)
				p.set("slide_recovery_timer", 0.0)
			if p.get("stun_timer") != null:
				p.set("stun_timer", 0.0)
			if p.get("pickup_block_timer") != null:
				p.set("pickup_block_timer", 0.0)

	# Coordinate Phase 5 TeamTacticalAI & Phase 6 GoalkeeperAI for the active set-piece
	if ai_controller != null and is_instance_valid(ai_controller) and ai_controller.has_method("configure_set_piece"):
		ai_controller.call(
			"configure_set_piece",
			true,
			restart_type,
			int(setup.get("awarded_team_id", 0)),
			bool(setup.get("gk_penalty_line", false))
		)

	active_setup = setup
	setup_timer = cfg.restart_setup_duration
	is_waiting_restart = true
	last_restart_type = restart_type
	indirect_touch_required = false
	indirect_kicker_id = -1
	return setup


## Steps the restart countdown and executes the set-piece cleanly through a single
## controlled pathway back to LIVE play.
func step_restart(
	delta: float,
	home_players: Array,
	away_players: Array,
	ball: Node,
	rules: MatchRulesSystem,
	ai_controller: Node = null,
	force_execute: bool = false
) -> Dictionary:
	if not is_waiting_restart or active_setup.is_empty():
		return {"resumed": false, "executed": false}

	var dt: float = clampf(delta, 0.0, 5.0) if (not is_nan(delta) and not is_inf(delta)) else 0.0
	setup_timer = maxf(0.0, setup_timer - dt)
	if not force_execute and setup_timer > 0.0:
		return {"resumed": false, "executed": false, "remaining": setup_timer}

	var restart_type: String = str(active_setup.get("restart_type", "direct_free_kick"))
	var awarded_team: int = int(active_setup.get("awarded_team_id", 0))
	var taker: Node2D = active_setup.get("taker", null) as Node2D
	var teammates: Array = home_players if awarded_team == 0 else away_players
	var opponents: Array = away_players if awarded_team == 0 else home_players
	var aim_dir: Vector2 = active_setup.get("aim_dir", Vector2(1.0 if awarded_team == 0 else -1.0, 0.0)) as Vector2
	var kick_type: int = int(active_setup.get("kick_type", BallTrajectory.KickType.GROUND_PASS))
	var kick_charge: float = float(active_setup.get("kick_charge", 0.25))
	var use_shoot: bool = bool(active_setup.get("use_shoot_action", false))
	var is_direct: bool = bool(active_setup.get("is_direct", true))

	# Restore normal AI & GoalkeeperAI behavior before kicking so GK reacts cleanly to penalties/free kicks
	if ai_controller != null and is_instance_valid(ai_controller) and ai_controller.has_method("configure_set_piece"):
		ai_controller.call("configure_set_piece", false, "", -1, false)

	# Transition legally to LIVE before releasing ball into live physics
	if rules != null and rules.state != MatchRulesSystem.FlowState.LIVE:
		rules.transition_to(MatchRulesSystem.FlowState.LIVE, "resumed_from_" + restart_type)

	if ball != null and is_instance_valid(ball):
		if ball.get("is_active") != null:
			ball.set("is_active", true)

		if taker != null and is_instance_valid(taker):
			# Give temporary dead-ball possession to taker so Phase 4 FootballActionSystem executes the kick cleanly
			if ball.has_method("set_owner_player"):
				ball.call("set_owner_player", taker, true)

			var executed_ok: bool = false
			if use_shoot and taker.has_method("perform_shoot"):
				executed_ok = bool(taker.call("perform_shoot", ball, aim_dir, kick_type, opponents, kick_charge, false, kick_type == int(BallTrajectory.KickType.FINESSE_SHOT)))
			elif taker.has_method("perform_pass"):
				executed_ok = bool(taker.call("perform_pass", ball, teammates, aim_dir, kick_type, opponents, kick_charge, false))

			if not executed_ok and ball.has_method("kick"):
				ball.call("kick", aim_dir, 460.0, taker, use_shoot, not use_shoot, 35.0 if kick_type == int(BallTrajectory.KickType.LOFTED_PASS) else 0.0)

			if not is_direct:
				indirect_touch_required = true
				indirect_kicker_id = taker.get_instance_id()

	is_waiting_restart = false
	completed_restarts += 1
	var done_type: String = restart_type
	active_setup = {}
	return {
		"resumed": true,
		"executed": true,
		"restart_type": done_type,
		"taker": taker,
		"indirect_touch_required": indirect_touch_required
	}


## Clears indirect free-kick second-touch restriction as soon as another player touches the ball.
func notify_ball_touch(player: Node) -> void:
	if not indirect_touch_required or player == null or not is_instance_valid(player):
		return
	if player.get_instance_id() != indirect_kicker_id:
		indirect_touch_required = false
		indirect_kicker_id = -1
