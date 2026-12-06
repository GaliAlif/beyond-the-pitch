class_name OffsideSystem
extends RefCounted

## Phase 7 Authentic FIFA Law 11 Offside System.
## - Captures attacking teammates' positions strictly at the moment a teammate plays the ball.
## - Uses the second-last opponent reference line and opponent-half requirement.
## - Treats attackers level with the second-last opponent (within tolerance) as ONSIDE.
## - Never flags a player merely for standing in an offside position; calls offside ONLY
##   upon active involvement (touching/playing the ball or directly interfering with an opponent).
## - Zero per-frame array allocations.

var snapshot_active: bool = false
var passer_team_id: int = -1
var passer_id: int = -1
var attack_direction: int = 1
var pass_ball_pos: Vector2 = PitchGeometry.CENTER_SPOT
var second_last_opponent_x: float = PitchGeometry.CENTER_SPOT.x
var offside_line_x: float = PitchGeometry.CENTER_SPOT.x

# Map of flagged_player_instance_id -> Dictionary { "player": Node2D, "snapshot_pos": Vector2 }
var _flagged: Dictionary = {}


func reset() -> void:
	snapshot_active = false
	passer_team_id = -1
	passer_id = -1
	attack_direction = 1
	pass_ball_pos = PitchGeometry.CENTER_SPOT
	second_last_opponent_x = PitchGeometry.CENTER_SPOT.x
	offside_line_x = PitchGeometry.CENTER_SPOT.x
	_flagged.clear()


func has_flagged_players() -> bool:
	return snapshot_active and not _flagged.is_empty()


func is_player_flagged(player: Node) -> bool:
	if not snapshot_active or player == null or not is_instance_valid(player):
		return false
	return _flagged.has(player.get_instance_id())


func get_flagged_count() -> int:
	return _flagged.size() if snapshot_active else 0


## Computes the X coordinate of the second-last defending opponent along attack_dir
## with zero heap allocations.
static func compute_second_last_opponent_x(opponents: Array, attack_dir: int) -> float:
	var dir_sign: float = 1.0 if attack_dir >= 0 else -1.0
	var own_goal_x: float = PitchGeometry.RIGHT_GOAL_CENTER.x if attack_dir >= 0 else PitchGeometry.LEFT_GOAL_CENTER.x
	var best_1: float = -INF
	var best_2: float = -INF
	var valid_count: int = 0

	for item in opponents:
		var opp: Node2D = item as Node2D
		if opp == null or not is_instance_valid(opp):
			continue
		if opp.get("is_substitute") == true or opp.get("is_dismissed") == true:
			continue
		valid_count += 1
		var proj: float = opp.global_position.x * dir_sign
		if proj > best_1:
			best_2 = best_1
			best_1 = proj
		elif proj > best_2:
			best_2 = proj

	if valid_count < 2:
		return own_goal_x
	return best_2 * dir_sign


## Evaluates whether a single attacker is in an offside position at the kick frame.
static func is_in_offside_position(
	player_pos: Vector2,
	ball_pos: Vector2,
	second_last_opp_x: float,
	attack_dir: int,
	config: RefereeConfig = null
) -> bool:
	var cfg: RefereeConfig = config if config != null else RefereeConfig.new()
	var dir_sign: float = 1.0 if attack_dir >= 0 else -1.0
	var half_x: float = PitchGeometry.CENTER_SPOT.x

	# 1. Opponent half requirement: players in their own half (or on the halfway line) cannot be offside
	var past_halfway: float = (player_pos.x - half_x) * dir_sign
	if past_halfway <= cfg.offside_tolerance_units:
		return false

	# 2. Must be strictly ahead of the ball (level with or behind ball is ONSIDE)
	var ahead_of_ball: float = (player_pos.x - ball_pos.x) * dir_sign
	if ahead_of_ball <= cfg.offside_tolerance_units:
		return false

	# 3. Must be strictly ahead of the second-last opponent (level defender is ONSIDE)
	var ahead_of_second_last: float = (player_pos.x - second_last_opp_x) * dir_sign
	return ahead_of_second_last > cfg.offside_tolerance_units


## Captures a snapshot of all attacking teammates in offside positions at the exact pass frame.
## Note: Goal kicks, corner kicks, and throw-ins are exempt from offside per Law 11.
func record_pass_snapshot(
	passer: Node,
	ball_pos: Vector2,
	teammates: Array,
	opponents: Array,
	attack_dir: int,
	config: RefereeConfig = null,
	exempt_restart: bool = false
) -> Dictionary:
	reset()
	if exempt_restart or passer == null or not is_instance_valid(passer):
		return {"snapshot_active": false, "flagged_count": 0, "offside_line_x": PitchGeometry.CENTER_SPOT.x}

	var cfg: RefereeConfig = config if config != null else RefereeConfig.new()
	var dir_sign: float = 1.0 if attack_dir >= 0 else -1.0
	passer_team_id = int(passer.get("team_id"))
	passer_id = passer.get_instance_id()
	attack_direction = 1 if attack_dir >= 0 else -1
	pass_ball_pos = ball_pos
	second_last_opponent_x = compute_second_last_opponent_x(opponents, attack_direction)

	# Effective offside line is the most attacking of: halfway line, ball X, and second-last defender X
	var line_proj: float = maxf(
		PitchGeometry.CENTER_SPOT.x * dir_sign,
		maxf(ball_pos.x * dir_sign, second_last_opponent_x * dir_sign)
	)
	offside_line_x = line_proj * dir_sign

	for item in teammates:
		var mate: Node2D = item as Node2D
		if mate == null or not is_instance_valid(mate) or mate == passer:
			continue
		if mate.get("is_substitute") == true or mate.get("is_dismissed") == true:
			continue
		if is_in_offside_position(mate.global_position, ball_pos, second_last_opponent_x, attack_direction, cfg):
			_flagged[mate.get_instance_id()] = {
				"player": mate,
				"snapshot_pos": PitchGeometry.clamp_to_pitch(mate.global_position, 18.0)
			}

	snapshot_active = not _flagged.is_empty()
	return {
		"snapshot_active": snapshot_active,
		"flagged_count": _flagged.size(),
		"second_last_opponent_x": second_last_opponent_x,
		"offside_line_x": offside_line_x
	}


## Evaluates active involvement during ball flight / reception.
## Standing in an offside position NEVER triggers offside; only touching the ball
## or directly interfering with an opponent playing the ball does.
func evaluate_active_involvement(
	ball_pos: Vector2,
	ball_owner: Node,
	last_touch_player: Node,
	opponents: Array,
	config: RefereeConfig = null
) -> Dictionary:
	var none_res: Dictionary = {
		"is_offside": false,
		"offender": null,
		"awarded_team_id": -1,
		"restart_spot": Vector2.ZERO,
		"restart_type": "none",
		"reason": "none"
	}
	if not snapshot_active or _flagged.is_empty():
		return none_res

	var cfg: RefereeConfig = config if config != null else RefereeConfig.new()

	# If an opponent deliberately takes possession, the phase resets (no offside)
	if ball_owner != null and is_instance_valid(ball_owner):
		if int(ball_owner.get("team_id")) != passer_team_id:
			reset()
			none_res["reason"] = "opponent_gained_control"
			return none_res

	# 1. Direct touch / possession by a flagged player
	for candidate in [ball_owner, last_touch_player]:
		if candidate != null and is_instance_valid(candidate):
			var cid: int = candidate.get_instance_id()
			if cid != passer_id and _flagged.has(cid):
				var entry: Dictionary = _flagged[cid] as Dictionary
				var spot: Vector2 = entry.get("snapshot_pos", (candidate as Node2D).global_position) as Vector2
				var awarded: int = 1 - passer_team_id
				reset()
				return {
					"is_offside": true,
					"offender": candidate,
					"awarded_team_id": awarded,
					"restart_spot": spot,
					"restart_type": "indirect_free_kick",
					"reason": "offside_played_ball"
				}

	# 2. Direct interference with an opponent/GK attempting to play the loose ball
	if ball_owner == null:
		for cid in _flagged.keys():
			var entry: Dictionary = _flagged[cid] as Dictionary
			var flagged_p: Node2D = entry.get("player", null) as Node2D
			if flagged_p == null or not is_instance_valid(flagged_p):
				continue
			if flagged_p.global_position.distance_to(ball_pos) <= cfg.offside_active_touch_radius:
				# Check if actively contesting/interfering with a nearby opponent for the ball
				for opp_item in opponents:
					var opp: Node2D = opp_item as Node2D
					if opp == null or not is_instance_valid(opp):
						continue
					if opp.global_position.distance_to(ball_pos) <= cfg.offside_interference_radius and flagged_p.global_position.distance_to(opp.global_position) <= cfg.offside_interference_radius:
						var spot: Vector2 = entry.get("snapshot_pos", flagged_p.global_position) as Vector2
						var awarded: int = 1 - passer_team_id
						reset()
						return {
							"is_offside": true,
							"offender": flagged_p,
							"awarded_team_id": awarded,
							"restart_spot": spot,
							"restart_type": "indirect_free_kick",
							"reason": "offside_interfering_with_opponent"
						}

	return none_res
