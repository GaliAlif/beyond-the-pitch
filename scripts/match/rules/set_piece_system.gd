class_name SetPieceSystem
extends RefCounted

## Phase 7 Modular Set-Piece Layout & Tactical Shape Builder.
## Computes legal ball spots, taker selection, defensive walls, goalkeeper penalty line
## placement, and attacking/defending formations for all 7 official match restarts:
## Kickoff, Throw-In, Goal Kick, Corner Kick, Direct Free Kick, Indirect Free Kick, Penalty.
## Adapts cleanly when either team has fewer than 11 players due to red-card dismissal.


static func build_setup(
	restart_type: String,
	awarded_team_id: int,
	raw_spot: Vector2,
	home_players: Array,
	away_players: Array,
	config: RefereeConfig = null
) -> Dictionary:
	var cfg: RefereeConfig = config if config != null else RefereeConfig.new()
	var atk_team: int = 0 if awarded_team_id == 0 else 1
	var def_team: int = 1 - atk_team
	var atk_dir: int = 1 if atk_team == 0 else -1
	var def_dir: int = -atk_dir

	var atk_list: Array = _filter_active(home_players if atk_team == 0 else away_players)
	var def_list: Array = _filter_active(away_players if atk_team == 0 else home_players)

	var atk_gk: Node2D = _find_gk(atk_list)
	var def_gk: Node2D = _find_gk(def_list)
	var atk_out: Array = _filter_outfield(atk_list)
	var def_out: Array = _filter_outfield(def_list)

	var positions: Dictionary = {}
	var facings: Dictionary = {}
	var wall_players: Array = []

	var flow_state: int = MatchRulesSystem.FlowState.FREE_KICK
	var ball_spot: Vector2 = PitchGeometry.clamp_to_pitch(raw_spot, 14.0)
	var taker: Node2D = null
	var is_direct: bool = true
	var gk_penalty_line: bool = false
	var aim_dir: Vector2 = Vector2(float(atk_dir), 0.0)
	var kick_type: int = int(BallTrajectory.KickType.GROUND_PASS)
	var kick_charge: float = 0.25
	var use_shoot_action: bool = false

	var atk_goal: Vector2 = PitchGeometry.get_attack_goal_center(atk_dir)
	var own_goal: Vector2 = PitchGeometry.get_own_goal_center(atk_dir)
	var def_pen: Rect2 = PitchGeometry.RIGHT_PENALTY_RECT if atk_dir >= 0 else PitchGeometry.LEFT_PENALTY_RECT
	var own_pen: Rect2 = PitchGeometry.LEFT_PENALTY_RECT if atk_dir >= 0 else PitchGeometry.RIGHT_PENALTY_RECT

	# Default GK positions (overridden specifically for Goal Kick / Penalty / Free Kick / Corner)
	if atk_gk != null:
		positions[atk_gk.get_instance_id()] = Vector2(own_goal.x + float(atk_dir) * 52.0, PitchGeometry.CENTER_SPOT.y)
		facings[atk_gk.get_instance_id()] = Vector2(float(atk_dir), 0.0)
	if def_gk != null:
		positions[def_gk.get_instance_id()] = Vector2(atk_goal.x + float(def_dir) * 44.0, PitchGeometry.CENTER_SPOT.y)
		facings[def_gk.get_instance_id()] = Vector2(float(def_dir), 0.0)

	match restart_type:
		"kickoff":
			flow_state = MatchRulesSystem.FlowState.KICKOFF
			ball_spot = PitchGeometry.CENTER_SPOT
			is_direct = true
			taker = _pick_best_by_role(atk_out, ["ST", "CAM", "CM"], ball_spot)
			_place_kickoff(atk_out, def_out, taker, atk_dir, def_dir, positions, facings, cfg)
			aim_dir = Vector2(-float(atk_dir) * 0.7, 0.7).normalized()
			kick_type = int(BallTrajectory.KickType.GROUND_PASS)
			kick_charge = 0.14

		"throw_in":
			flow_state = MatchRulesSystem.FlowState.THROW_IN
			is_direct = false
			var pr: Rect2 = PitchGeometry.PITCH_RECT
			var is_top: bool = raw_spot.y <= PitchGeometry.CENTER_SPOT.y
			ball_spot = Vector2(
				clampf(raw_spot.x, pr.position.x + 28.0, pr.end.x - 28.0),
				pr.position.y + 4.0 if is_top else pr.end.y - 4.0
			)
			var inward_y: float = 1.0 if is_top else -1.0
			taker = _pick_nearest_outfield(atk_out, ball_spot)
			if taker != null:
				positions[taker.get_instance_id()] = Vector2(ball_spot.x, ball_spot.y + inward_y * 6.0)
				facings[taker.get_instance_id()] = Vector2(float(atk_dir) * 0.45, inward_y).normalized()
			_place_throw_in(atk_out, def_out, taker, ball_spot, atk_dir, inward_y, positions, facings, cfg)
			aim_dir = Vector2(float(atk_dir) * 0.55, inward_y * 0.84).normalized()
			kick_type = int(BallTrajectory.KickType.GROUND_PASS)
			kick_charge = 0.18

		"goal_kick":
			flow_state = MatchRulesSystem.FlowState.GOAL_KICK
			is_direct = true
			var goal_box: Rect2 = PitchGeometry.LEFT_GOAL_AREA_RECT if atk_dir >= 0 else PitchGeometry.RIGHT_GOAL_AREA_RECT
			ball_spot = Vector2(
				goal_box.end.x - 18.0 if atk_dir >= 0 else goal_box.position.x + 18.0,
				PitchGeometry.CENTER_SPOT.y
			)
			taker = atk_gk if atk_gk != null else _pick_nearest_outfield(atk_out, ball_spot)
			if taker != null:
				positions[taker.get_instance_id()] = ball_spot - Vector2(float(atk_dir) * 18.0, 0.0)
				facings[taker.get_instance_id()] = Vector2(float(atk_dir), 0.0)
			_place_goal_kick(atk_out, def_out, taker, ball_spot, own_pen, atk_dir, positions, facings, cfg)
			aim_dir = Vector2(float(atk_dir), -0.35).normalized()
			kick_type = int(BallTrajectory.KickType.GROUND_PASS)
			kick_charge = 0.22

		"corner":
			flow_state = MatchRulesSystem.FlowState.CORNER
			is_direct = true
			var is_top_c: bool = raw_spot.y <= PitchGeometry.CENTER_SPOT.y
			if atk_dir >= 0:
				ball_spot = PitchGeometry.CORNER_TOP_RIGHT if is_top_c else PitchGeometry.CORNER_BOTTOM_RIGHT
			else:
				ball_spot = PitchGeometry.CORNER_TOP_LEFT if is_top_c else PitchGeometry.CORNER_BOTTOM_LEFT
			taker = _pick_best_by_role(atk_out, ["LW", "RW", "LB", "RB", "CAM"], ball_spot)
			var to_box: Vector2 = (Vector2(atk_goal.x + float(def_dir) * 165.0, PitchGeometry.CENTER_SPOT.y) - ball_spot).normalized()
			if taker != null:
				positions[taker.get_instance_id()] = PitchGeometry.clamp_to_pitch(ball_spot - to_box * 14.0, 10.0)
				facings[taker.get_instance_id()] = to_box
			if def_gk != null:
				positions[def_gk.get_instance_id()] = Vector2(atk_goal.x + float(def_dir) * 28.0, PitchGeometry.CENTER_SPOT.y + (-18.0 if is_top_c else 18.0))
				facings[def_gk.get_instance_id()] = (ball_spot - (positions[def_gk.get_instance_id()] as Vector2)).normalized()
			_place_corner(atk_out, def_out, taker, ball_spot, atk_goal, atk_dir, def_dir, is_top_c, positions, facings, cfg)
			aim_dir = to_box
			kick_type = int(BallTrajectory.KickType.LOFTED_PASS)
			kick_charge = 0.72

		"penalty":
			flow_state = MatchRulesSystem.FlowState.PENALTY
			is_direct = true
			gk_penalty_line = true
			ball_spot = PitchGeometry.RIGHT_PENALTY_SPOT if atk_dir >= 0 else PitchGeometry.LEFT_PENALTY_SPOT
			taker = _pick_best_shooter(atk_out)
			if taker != null:
				positions[taker.get_instance_id()] = ball_spot - Vector2(float(atk_dir) * 58.0, 0.0)
				facings[taker.get_instance_id()] = Vector2(float(atk_dir), 0.0)
			if def_gk != null:
				# Strict FIFA Law 14: Defending GK stands directly on the goal line between posts
				positions[def_gk.get_instance_id()] = Vector2(atk_goal.x + float(def_dir) * 10.0, PitchGeometry.CENTER_SPOT.y)
				facings[def_gk.get_instance_id()] = Vector2(float(def_dir), 0.0)
			_place_penalty_non_takers(atk_out, def_out, taker, ball_spot, def_pen, atk_dir, positions, facings, cfg)
			aim_dir = Vector2(float(atk_dir), -0.18).normalized()
			kick_type = int(BallTrajectory.KickType.NORMAL_SHOT)
			kick_charge = 0.52
			use_shoot_action = true

		"indirect_free_kick":
			flow_state = MatchRulesSystem.FlowState.FREE_KICK
			is_direct = false
			ball_spot = _clamp_free_kick_spot(raw_spot, atk_dir)
			taker = _pick_best_by_role(atk_out, ["CM", "CDM", "CAM", "CB"], ball_spot)
			var to_goal_i: Vector2 = (atk_goal - ball_spot).normalized()
			if taker != null:
				positions[taker.get_instance_id()] = PitchGeometry.clamp_to_pitch(ball_spot - to_goal_i * 22.0, 14.0)
				facings[taker.get_instance_id()] = to_goal_i
			wall_players = _place_free_kick(atk_out, def_out, taker, def_gk, ball_spot, atk_goal, atk_dir, def_dir, false, positions, facings, cfg)
			aim_dir = to_goal_i.rotated(0.28)
			kick_type = int(BallTrajectory.KickType.GROUND_PASS)
			kick_charge = 0.22

		_:
			# "direct_free_kick" (default)
			flow_state = MatchRulesSystem.FlowState.FREE_KICK
			is_direct = true
			ball_spot = _clamp_free_kick_spot(raw_spot, atk_dir)
			taker = _pick_best_shooter(atk_out)
			var to_goal_d: Vector2 = (atk_goal - ball_spot).normalized()
			if taker != null:
				positions[taker.get_instance_id()] = PitchGeometry.clamp_to_pitch(ball_spot - to_goal_d * 28.0, 14.0)
				facings[taker.get_instance_id()] = to_goal_d
			wall_players = _place_free_kick(atk_out, def_out, taker, def_gk, ball_spot, atk_goal, atk_dir, def_dir, true, positions, facings, cfg)
			aim_dir = to_goal_d
			var dist_goal: float = ball_spot.distance_to(atk_goal)
			if dist_goal <= 540.0:
				use_shoot_action = true
				kick_type = int(BallTrajectory.KickType.FINESSE_SHOT)
				kick_charge = 0.56
			else:
				kick_type = int(BallTrajectory.KickType.LOFTED_PASS)
				kick_charge = 0.65

	return {
		"restart_type": restart_type,
		"flow_state": flow_state,
		"awarded_team_id": atk_team,
		"defending_team_id": def_team,
		"ball_spot": ball_spot,
		"taker": taker,
		"defending_gk": def_gk,
		"attacking_gk": atk_gk,
		"wall_players": wall_players,
		"positions": positions,
		"facings": facings,
		"gk_penalty_line": gk_penalty_line,
		"is_direct": is_direct,
		"aim_dir": aim_dir,
		"kick_type": kick_type,
		"kick_charge": kick_charge,
		"use_shoot_action": use_shoot_action
	}


# ==============================================================================
# RESTART-SPECIFIC LEGAL PLACEMENT ROUTINES
# ==============================================================================

static func _place_kickoff(
	atk_out: Array,
	def_out: Array,
	taker: Node2D,
	atk_dir: int,
	def_dir: int,
	positions: Dictionary,
	facings: Dictionary,
	cfg: RefereeConfig
) -> void:
	var c: Vector2 = PitchGeometry.CENTER_SPOT
	var half_x: float = c.x
	var a_sign: float = float(atk_dir)
	var d_sign: float = float(def_dir)

	if taker != null:
		positions[taker.get_instance_id()] = c - Vector2(a_sign * 18.0, 0.0)
		facings[taker.get_instance_id()] = Vector2(a_sign, 0.0)

	var a_idx: int = 0
	for item in atk_out:
		var p: Node2D = item as Node2D
		if p == taker:
			continue
		var col: int = a_idx % 3
		var row: int = a_idx / 3
		var px: float = half_x - a_sign * (85.0 + float(row) * 190.0)
		var py: float = c.y + (float(col) - 1.0) * 230.0
		positions[p.get_instance_id()] = PitchGeometry.clamp_to_pitch(Vector2(px, py), 24.0)
		facings[p.get_instance_id()] = Vector2(a_sign, 0.0)
		a_idx += 1

	var d_idx: int = 0
	for item in def_out:
		var p: Node2D = item as Node2D
		var col: int = d_idx % 3
		var row: int = d_idx / 3
		# Strictly in defending half & outside center circle clearance
		var px: float = half_x - d_sign * (cfg.kickoff_opponent_radius + 35.0 + float(row) * 195.0)
		var py: float = c.y + (float(col) - 1.0) * 240.0
		var pos: Vector2 = PitchGeometry.clamp_to_pitch(Vector2(px, py), 24.0)
		if pos.distance_to(c) < cfg.kickoff_opponent_radius:
			pos = c + (pos - c).normalized() * (cfg.kickoff_opponent_radius + 10.0)
		positions[p.get_instance_id()] = pos
		facings[p.get_instance_id()] = Vector2(d_sign, 0.0)
		d_idx += 1


static func _place_throw_in(
	atk_out: Array,
	def_out: Array,
	taker: Node2D,
	ball_spot: Vector2,
	atk_dir: int,
	inward_y: float,
	positions: Dictionary,
	facings: Dictionary,
	cfg: RefereeConfig
) -> void:
	var a_sign: float = float(atk_dir)
	var support_offsets: Array[Vector2] = [
		Vector2(a_sign * 115.0, inward_y * 125.0),
		Vector2(-a_sign * 105.0, inward_y * 115.0),
		Vector2(a_sign * 210.0, inward_y * 235.0),
		Vector2(a_sign * 65.0, inward_y * 290.0)
	]
	var a_idx: int = 0
	for item in atk_out:
		var p: Node2D = item as Node2D
		if p == taker:
			continue
		var pos: Vector2
		if a_idx < support_offsets.size():
			pos = PitchGeometry.clamp_to_pitch(ball_spot + support_offsets[a_idx], 26.0)
		else:
			var rem: int = a_idx - support_offsets.size()
			pos = PitchGeometry.clamp_to_pitch(Vector2(ball_spot.x - a_sign * (180.0 + float(rem) * 95.0), PitchGeometry.CENTER_SPOT.y + (float(rem % 3) - 1.0) * 210.0), 26.0)
		positions[p.get_instance_id()] = pos
		facings[p.get_instance_id()] = (ball_spot - pos).normalized()
		a_idx += 1

	var d_idx: int = 0
	for item in def_out:
		var p: Node2D = item as Node2D
		var offset := Vector2(a_sign * (75.0 + float(d_idx % 4) * 110.0), inward_y * (105.0 + float(d_idx / 4) * 180.0))
		var pos: Vector2 = PitchGeometry.clamp_to_pitch(ball_spot + offset, 26.0)
		if pos.distance_to(ball_spot) < cfg.throw_in_opponent_min_dist:
			pos = PitchGeometry.clamp_to_pitch(ball_spot + Vector2(a_sign * 0.4, inward_y * 0.92).normalized() * (cfg.throw_in_opponent_min_dist + 16.0), 26.0)
		positions[p.get_instance_id()] = pos
		facings[p.get_instance_id()] = (ball_spot - pos).normalized()
		d_idx += 1


static func _place_goal_kick(
	atk_out: Array,
	def_out: Array,
	taker: Node2D,
	ball_spot: Vector2,
	own_pen: Rect2,
	atk_dir: int,
	positions: Dictionary,
	facings: Dictionary,
	cfg: RefereeConfig
) -> void:
	var a_sign: float = float(atk_dir)
	var own_goal_x: float = PitchGeometry.get_own_goal_center(atk_dir).x
	var cy: float = PitchGeometry.CENTER_SPOT.y

	# Structured build-up shape: split CBs wide near box edge, FBs wide, mids staggered, forwards upfield
	var build_offsets: Array[Vector2] = [
		Vector2(a_sign * 275.0, -210.0),
		Vector2(a_sign * 275.0, 210.0),
		Vector2(a_sign * 420.0, -430.0),
		Vector2(a_sign * 420.0, 430.0),
		Vector2(a_sign * 485.0, 0.0),
		Vector2(a_sign * 660.0, -170.0),
		Vector2(a_sign * 660.0, 170.0),
		Vector2(a_sign * 920.0, -340.0),
		Vector2(a_sign * 920.0, 340.0),
		Vector2(a_sign * 1020.0, 0.0)
	]
	var a_idx: int = 0
	for item in atk_out:
		var p: Node2D = item as Node2D
		if p == taker:
			continue
		var off: Vector2 = build_offsets[a_idx % build_offsets.size()]
		var pos: Vector2 = PitchGeometry.clamp_to_pitch(Vector2(own_goal_x + off.x, cy + off.y), 26.0)
		positions[p.get_instance_id()] = pos
		facings[p.get_instance_id()] = Vector2(a_sign, 0.0)
		a_idx += 1

	# Law 16: ALL opposing players must remain strictly OUTSIDE the penalty area
	var min_opp_x: float = own_pen.end.x + cfg.penalty_box_clearance_margin + 20.0 if atk_dir >= 0 else own_pen.position.x - cfg.penalty_box_clearance_margin - 20.0
	var d_idx: int = 0
	for item in def_out:
		var p: Node2D = item as Node2D
		var row: int = d_idx / 3
		var col: int = d_idx % 3
		var px: float = min_opp_x + a_sign * (45.0 + float(row) * 215.0)
		var py: float = cy + (float(col) - 1.0) * 260.0
		var pos: Vector2 = PitchGeometry.clamp_to_pitch(Vector2(px, py), 26.0)
		if own_pen.has_point(pos):
			pos.x = min_opp_x
		positions[p.get_instance_id()] = pos
		facings[p.get_instance_id()] = (ball_spot - pos).normalized()
		d_idx += 1


static func _place_corner(
	atk_out: Array,
	def_out: Array,
	taker: Node2D,
	ball_spot: Vector2,
	atk_goal: Vector2,
	atk_dir: int,
	def_dir: int,
	is_top_corner: bool,
	positions: Dictionary,
	facings: Dictionary,
	cfg: RefereeConfig
) -> void:
	var d_sign: float = float(def_dir) # points back from target goal into pitch
	var cy: float = PitchGeometry.CENTER_SPOT.y
	var near_sign: float = -1.0 if is_top_corner else 1.0

	var atk_slots: Array[Vector2] = [
		Vector2(atk_goal.x + d_sign * 135.0, cy + near_sign * 95.0),   # Near post runner
		Vector2(atk_goal.x + d_sign * 185.0, cy),                       # Penalty spot target
		Vector2(atk_goal.x + d_sign * 155.0, cy - near_sign * 105.0),  # Far post target
		Vector2(atk_goal.x + d_sign * 255.0, cy + near_sign * 45.0),   # Central box crash
		Vector2(atk_goal.x + d_sign * 355.0, cy - near_sign * 30.0),   # Edge of box shooter
		Vector2(atk_goal.x + d_sign * 380.0, cy + near_sign * 180.0),  # Short corner / recycle
		Vector2(atk_goal.x + d_sign * 660.0, cy - 120.0),              # Rest defense 1
		Vector2(atk_goal.x + d_sign * 660.0, cy + 120.0),              # Rest defense 2
		Vector2(atk_goal.x + d_sign * 820.0, cy)                       # Deep sweeper
	]
	var a_idx: int = 0
	for item in atk_out:
		var p: Node2D = item as Node2D
		if p == taker:
			continue
		var pos: Vector2 = PitchGeometry.clamp_to_pitch(atk_slots[a_idx % atk_slots.size()], 24.0)
		positions[p.get_instance_id()] = pos
		facings[p.get_instance_id()] = (atk_goal - pos).normalized()
		a_idx += 1

	var def_slots: Array[Vector2] = [
		Vector2(atk_goal.x + d_sign * 85.0, cy + near_sign * 85.0),    # Near-post zonal
		Vector2(atk_goal.x + d_sign * 100.0, cy),                       # Six-yard center zonal
		Vector2(atk_goal.x + d_sign * 100.0, cy - near_sign * 95.0),   # Far-post zonal
		Vector2(atk_goal.x + d_sign * 170.0, cy + near_sign * 60.0),   # Marker 1
		Vector2(atk_goal.x + d_sign * 195.0, cy - near_sign * 25.0),   # Marker 2
		Vector2(atk_goal.x + d_sign * 175.0, cy - near_sign * 125.0),  # Marker 3
		Vector2(atk_goal.x + d_sign * 270.0, cy + near_sign * 155.0),  # Short corner screen (legal dist)
		Vector2(atk_goal.x + d_sign * 330.0, cy - near_sign * 50.0),   # Edge of box screen
		Vector2(atk_goal.x + d_sign * 580.0, cy + near_sign * 40.0),   # Counter outlet 1
		Vector2(atk_goal.x + d_sign * 680.0, cy - near_sign * 90.0)    # Counter outlet 2
	]
	var d_idx: int = 0
	for item in def_out:
		var p: Node2D = item as Node2D
		var pos: Vector2 = PitchGeometry.clamp_to_pitch(def_slots[d_idx % def_slots.size()], 24.0)
		if pos.distance_to(ball_spot) < cfg.corner_opponent_min_dist:
			var away_vec: Vector2 = (pos - ball_spot).normalized() if pos.distance_squared_to(ball_spot) > 1.0 else Vector2(d_sign, -near_sign).normalized()
			pos = PitchGeometry.clamp_to_pitch(ball_spot + away_vec * (cfg.corner_opponent_min_dist + 12.0), 24.0)
		positions[p.get_instance_id()] = pos
		facings[p.get_instance_id()] = (ball_spot - pos).normalized()
		d_idx += 1


static func _place_free_kick(
	atk_out: Array,
	def_out: Array,
	taker: Node2D,
	def_gk: Node2D,
	ball_spot: Vector2,
	atk_goal: Vector2,
	atk_dir: int,
	def_dir: int,
	is_direct: bool,
	positions: Dictionary,
	facings: Dictionary,
	cfg: RefereeConfig
) -> Array:
	var wall_players: Array = []
	var to_goal: Vector2 = (atk_goal - ball_spot).normalized()
	if to_goal.length_squared() < 0.001:
		to_goal = Vector2(float(atk_dir), 0.0)
	var perp := Vector2(-to_goal.y, to_goal.x)
	var dist_goal: float = ball_spot.distance_to(atk_goal)
	var a_sign: float = float(atk_dir)

	# Build defensive wall at legal 9.15m stand-off when within shooting range on a direct free kick
	var wall_count: int = 0
	if is_direct and dist_goal <= cfg.direct_fk_wall_max_goal_dist:
		wall_count = mini(def_out.size(), 4 if dist_goal <= 520.0 else 2)
	elif not is_direct and dist_goal <= 600.0:
		wall_count = mini(def_out.size(), 2)

	var wall_center: Vector2 = PitchGeometry.clamp_to_pitch(ball_spot + to_goal * cfg.free_kick_wall_distance, 24.0)
	for w in range(wall_count):
		var wp: Node2D = def_out[w] as Node2D
		var lateral: float = (float(w) - float(wall_count - 1) * 0.5) * 28.0
		var w_pos: Vector2 = PitchGeometry.clamp_to_pitch(wall_center + perp * lateral, 22.0)
		# Guarantee exact legal minimum stand-off from ball
		if w_pos.distance_to(ball_spot) < cfg.free_kick_wall_distance:
			w_pos = PitchGeometry.clamp_to_pitch(ball_spot + (w_pos - ball_spot).normalized() * (cfg.free_kick_wall_distance + 2.0), 22.0)
		positions[wp.get_instance_id()] = w_pos
		facings[wp.get_instance_id()] = -to_goal
		wall_players.append(wp)

	# Defending GK covers far post opposite the wall
	if def_gk != null:
		var wall_side: float = signf(ball_spot.y - PitchGeometry.CENTER_SPOT.y)
		var gk_y: float = PitchGeometry.CENTER_SPOT.y - wall_side * 24.0
		positions[def_gk.get_instance_id()] = Vector2(atk_goal.x + float(def_dir) * 28.0, clampf(gk_y, PitchGeometry.GOAL_Y_MIN + 18.0, PitchGeometry.GOAL_Y_MAX - 18.0))
		facings[def_gk.get_instance_id()] = (ball_spot - (positions[def_gk.get_instance_id()] as Vector2)).normalized()

	# Remaining defenders mark behind wall / defensive line (strictly >= legal distance from ball)
	var d_idx: int = 0
	for i in range(wall_count, def_out.size()):
		var dp: Node2D = def_out[i] as Node2D
		var depth: float = cfg.free_kick_wall_distance + 75.0 + float(d_idx / 3) * 110.0
		var lat: float = (float(d_idx % 3) - 1.0) * 175.0
		var pos: Vector2 = PitchGeometry.clamp_to_pitch(ball_spot + to_goal * minf(depth, maxf(180.0, dist_goal - 85.0)) + perp * lat, 26.0)
		if pos.distance_to(ball_spot) < cfg.free_kick_wall_distance:
			pos = PitchGeometry.clamp_to_pitch(ball_spot + to_goal * (cfg.free_kick_wall_distance + 12.0), 26.0)
		positions[dp.get_instance_id()] = pos
		facings[dp.get_instance_id()] = (ball_spot - pos).normalized()
		d_idx += 1

	# Attacking teammates: short lay-off option (especially vital for indirect FK!) + runners + rest defense
	var a_idx: int = 0
	for item in atk_out:
		var ap: Node2D = item as Node2D
		if ap == taker:
			continue
		var pos: Vector2
		if a_idx == 0:
			# Short lay-off / second-touch support option cleanly next to ball
			pos = PitchGeometry.clamp_to_pitch(ball_spot + perp * 68.0 + to_goal * 22.0, 24.0)
		elif a_idx <= 4:
			var spread: float = (float(a_idx - 2) * 135.0)
			pos = PitchGeometry.clamp_to_pitch(ball_spot + to_goal * minf(260.0, maxf(120.0, dist_goal - 130.0)) + perp * spread, 26.0)
		else:
			var rem: int = a_idx - 5
			pos = PitchGeometry.clamp_to_pitch(ball_spot - Vector2(a_sign * (185.0 + float(rem) * 85.0), (float(rem % 3) - 1.0) * 190.0), 26.0)
		positions[ap.get_instance_id()] = pos
		facings[ap.get_instance_id()] = to_goal
		a_idx += 1

	return wall_players


static func _place_penalty_non_takers(
	atk_out: Array,
	def_out: Array,
	taker: Node2D,
	pen_spot: Vector2,
	def_pen: Rect2,
	atk_dir: int,
	positions: Dictionary,
	facings: Dictionary,
	cfg: RefereeConfig
) -> void:
	# Law 14: All players other than kicker and defending GK MUST be outside penalty area
	# and behind (or level with) the penalty mark along the pitch axis.
	var a_sign: float = float(atk_dir)
	var line_x: float = (def_pen.position.x - cfg.penalty_box_clearance_margin - 24.0) if atk_dir >= 0 else (def_pen.end.x + cfg.penalty_box_clearance_margin + 24.0)
	var cy: float = PitchGeometry.CENTER_SPOT.y

	var a_idx: int = 0
	for item in atk_out:
		var ap: Node2D = item as Node2D
		if ap == taker:
			continue
		var row: int = a_idx / 4
		var col: int = a_idx % 4
		var py: float = cy + (float(col) - 1.5) * 145.0
		var px: float = line_x - a_sign * (float(row) * 90.0 + (32.0 if absf(py - cy) < 120.0 else 0.0))
		var pos: Vector2 = PitchGeometry.clamp_to_pitch(Vector2(px, py), 24.0)
		if def_pen.has_point(pos):
			pos.x = line_x
		positions[ap.get_instance_id()] = pos
		facings[ap.get_instance_id()] = (pen_spot - pos).normalized()
		a_idx += 1

	var d_idx: int = 0
	for item in def_out:
		var dp: Node2D = item as Node2D
		var row: int = d_idx / 4
		var col: int = d_idx % 4
		var py: float = cy + (float(col) - 1.5) * 135.0 + 36.0
		var px: float = line_x - a_sign * (22.0 + float(row) * 85.0 + (30.0 if absf(py - cy) < 120.0 else 0.0))
		var pos: Vector2 = PitchGeometry.clamp_to_pitch(Vector2(px, py), 24.0)
		if def_pen.has_point(pos):
			pos.x = line_x
		positions[dp.get_instance_id()] = pos
		facings[dp.get_instance_id()] = (pen_spot - pos).normalized()
		d_idx += 1


# ==============================================================================
# HELPERS
# ==============================================================================

static func _clamp_free_kick_spot(raw_spot: Vector2, atk_dir: int) -> Vector2:
	var spot: Vector2 = PitchGeometry.clamp_to_pitch(raw_spot, 24.0)
	# Indirect free kicks inside defending 6-yard box move to the parallel 6-yard line
	var def_goal_area: Rect2 = PitchGeometry.RIGHT_GOAL_AREA_RECT if atk_dir >= 0 else PitchGeometry.LEFT_GOAL_AREA_RECT
	if def_goal_area.has_point(spot):
		spot.x = def_goal_area.position.x - 14.0 if atk_dir >= 0 else def_goal_area.end.x + 14.0
	return spot


static func _filter_active(players: Array) -> Array:
	var out: Array = []
	for item in players:
		var p: Node2D = item as Node2D
		if p == null or not is_instance_valid(p):
			continue
		if p.get("is_substitute") == true or p.get("is_dismissed") == true:
			continue
		out.append(p)
	return out


static func _filter_outfield(players: Array) -> Array:
	var out: Array = []
	for item in players:
		var p: Node2D = item as Node2D
		if p != null and p.get("is_goalkeeper") != true:
			out.append(p)
	return out


static func _find_gk(players: Array) -> Node2D:
	for item in players:
		var p: Node2D = item as Node2D
		if p != null and p.get("is_goalkeeper") == true:
			return p
	return null


static func _pick_nearest_outfield(players: Array, target: Vector2) -> Node2D:
	var best: Node2D = null
	var best_d: float = INF
	for item in players:
		var p: Node2D = item as Node2D
		if p == null:
			continue
		var d: float = p.global_position.distance_squared_to(target)
		if d < best_d:
			best_d = d
			best = p
	return best


static func _pick_best_by_role(players: Array, preferred_codes: Array[String], fallback_pos: Vector2) -> Node2D:
	for code in preferred_codes:
		for item in players:
			var p: Node2D = item as Node2D
			if p != null and str(p.get("position_code")) == code:
				return p
	return _pick_nearest_outfield(players, fallback_pos)


static func _pick_best_shooter(players: Array) -> Node2D:
	var best: Node2D = null
	var best_score: float = -1.0
	for item in players:
		var p: Node2D = item as Node2D
		if p == null:
			continue
		var sh: float = float(p.get("shooting_attr")) if p.get("shooting_attr") != null else 55.0
		if p.get("is_user_controlled") == true:
			sh += 12.0
		if sh > best_score:
			best_score = sh
			best = p
	return best
