class_name BallInteractionSystem
extends RefCounted

## Handles player-ball collisions, interceptions, deflections, goalkeeper catch/parry,
## and loose-ball recovery across all 22 active footballers with zero per-frame allocations.


const NO_CONTACT_OUT: Dictionary = {"action": "none", "quality": 0.0}
const NO_LOOSE_OUT: Dictionary = {"action": "none", "player": null, "quality": 0.0}


static func extract_player_attrs(player: Node) -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {}
	var pd: Variant = player.get("player_data")
	if pd is PlayerData:
		var p: PlayerData = pd as PlayerData
		return {
			"pace": p.pace,
			"stamina": p.stamina,
			"strength": p.strength,
			"agility": p.agility,
			"shooting": p.shooting,
			"passing": p.passing,
			"dribbling": p.dribbling,
			"first_touch": p.first_touch,
			"vision": p.vision,
			"composure": p.composure,
			"decisions": p.decisions,
			"positioning": p.positioning,
			"tackling": p.tackling,
			"marking": p.marking,
			"interceptions": p.interceptions,
			"reflexes": p.reflexes,
			"handling": p.handling,
			"preferred_foot": p.preferred_foot
		}
	return {
		"pace": int(player.get("pace_attr")),
		"stamina": int(player.get("stamina_attr")),
		"strength": int(player.get("strength_attr")),
		"agility": int(player.get("agility_attr")),
		"shooting": int(player.get("shooting_attr")),
		"passing": int(player.get("passing_attr")),
		"dribbling": int(player.get("dribbling_attr")),
		"first_touch": int(player.get("first_touch_attr")),
		"vision": int(player.get("vision_attr")),
		"composure": int(player.get("composure_attr")),
		"decisions": int(player.get("decisions_attr")),
		"positioning": int(player.get("positioning_attr")) if player.get("positioning_attr") != null else 58,
		"tackling": int(player.get("tackling_attr")),
		"interceptions": int(player.get("interceptions_attr")),
		"reflexes": int(player.get("reflexes_attr")),
		"handling": int(player.get("handling_attr")),
		"preferred_foot": str(player.get("preferred_foot"))
	}


## Evaluates a single player interacting with a free/in-flight ball:
## Returns { "action": "none" | "trapped" | "gk_catch" | "gk_parry" | "deflected", "quality": float }
static func evaluate_player_ball_contact(
	physics: BallPhysicsComponent,
	control: BallControlSystem,
	player: Node,
	last_touch_player: Node,
	pending_pass_sender: Node,
	last_kick_was_shot: bool,
	config: BallPhysicsConfig,
	rng: RandomNumberGenerator = null,
	opponents: Array = []
) -> Dictionary:
	if player == null or not is_instance_valid(player):
		return NO_CONTACT_OUT
	if control.owner_player != null:
		return NO_CONTACT_OUT
	if float(player.get("pickup_block_timer")) > 0.0 or float(player.get("stun_timer")) > 0.0:
		return NO_CONTACT_OUT
	if control.contest_lock_timer > 0.0 and last_touch_player == player:
		return NO_CONTACT_OUT

	var is_gk: bool = bool(player.get("is_goalkeeper"))
	var gk_h_bonus: float = 0.0
	var gk_r_bonus: float = 0.0
	if is_gk:
		var hb: Variant = player.get("dive_height_bonus")
		if hb is float or hb is int:
			gk_h_bonus = maxf(0.0, float(hb))
		var rb: Variant = player.get("dive_reach_bonus")
		if rb is float or rb is int:
			gk_r_bonus = maxf(0.0, float(rb))

	var max_h: float = (config.gk_reach_height + gk_h_bonus) if is_gk else config.trap_max_height
	if physics.height > max_h:
		return NO_CONTACT_OUT

	var player_pos: Vector2 = (player as Node2D).global_position
	var reach: float = (config.gk_trap_radius + gk_r_bonus) if is_gk else config.trap_radius
	# Friendly pass reception magnet keeps passing crisp
	if pending_pass_sender != null and is_instance_valid(pending_pass_sender) and pending_pass_sender != player:
		if int(pending_pass_sender.get("team_id")) == int(player.get("team_id")):
			reach += 6.0

	var diff: Vector2 = physics.position - player_pos
	var dist_sq: float = diff.length_squared()
	if dist_sq > reach * reach:
		return NO_CONTACT_OUT

	var attrs: Dictionary = extract_player_attrs(player)
	var ball_speed: float = physics.velocity.length()

	# 1. Goalkeeper shot handling (Phase 6 Catch vs Safe-Zone Parry vs Emergency Deflection)
	if is_gk and last_kick_was_shot and ball_speed > 340.0:
		var attack_dir: int = int(player.get("attack_direction"))
		var is_diving: bool = (player.get("is_diving") == true)
		var stretch_ratio: float = clampf(sqrt(dist_sq) / maxf(1.0, reach), 0.0, 1.2)
		var save_dec: Dictionary = GoalkeeperAI.decide_catch_or_parry(
			player_pos,
			attrs,
			attack_dir,
			physics.position,
			physics.velocity,
			physics.height,
			is_diving,
			stretch_ratio,
			opponents,
			null,
			rng
		)
		var save_out: String = str(save_dec.get("outcome", "miss"))
		if save_out == "miss":
			player.set("pickup_block_timer", 0.30)
			return {"action": "none", "quality": 0.0}

		if save_out == "catch":
			var was_aerial: bool = physics.height >= 24.0
			var trap_res: Dictionary = control.attempt_trap(physics, player, attrs, config, true)
			return {"action": "gk_catch", "quality": float(trap_res.get("quality", 1.0)), "aerial": was_aerial}

		# Controlled safe-zone parry or emergency fingertip deflection cleanly outward away from own goal & center box
		var parry_dir: Vector2 = save_dec.get("parry_dir", Vector2(float(attack_dir) * 0.46, 0.888).normalized()) as Vector2
		var parry_spd: float = float(save_dec.get("parry_speed", 210.0 + ball_speed * 0.24))
		var parry_vz: float = float(save_dec.get("parry_vz", 110.0))
		physics.apply_impulse(parry_dir * parry_spd, parry_vz, Vector3(-0.22, 0.0, 0.0), physics.height, config)
		control.set_in_flight(0.18)
		player.set("pickup_block_timer", 0.24)
		return {
			"action": "gk_parry",
			"quality": 0.72 if save_out == "parry_safe" else 0.55,
			"parry_type": save_out,
			"parry_dir": parry_dir
		}

	# 1b. Goalkeeper clean aerial claim on crosses / lofted balls
	if is_gk and physics.height >= 24.0 and ball_speed <= 520.0:
		var air_trap: Dictionary = control.attempt_trap(physics, player, attrs, config, true)
		if bool(air_trap.get("trapped", false)):
			return {"action": "gk_catch", "quality": float(air_trap.get("quality", 1.0)), "aerial": true}

	# 2. Fast shot / driven ball striking an outfielder -> Interception Trap vs Body Deflection
	var is_opponent_ball: bool = (
		last_touch_player != null
		and is_instance_valid(last_touch_player)
		and int(last_touch_player.get("team_id")) != int(player.get("team_id"))
	)
	if not is_gk and ball_speed > 540.0 and is_opponent_ball:
		var interceptions: float = clampf(float(attrs.get("interceptions", 50)), 1.0, 100.0)
		var first_touch: float = clampf(float(attrs.get("first_touch", 55)), 1.0, 100.0)
		var agility: float = clampf(float(attrs.get("agility", 55)), 1.0, 100.0)
		var clean_intercept_prob: float = clampf(
			0.25 + ((interceptions * 0.45 + first_touch * 0.35 + agility * 0.20) / 100.0) * 0.55 - (ball_speed - 540.0) / 1200.0,
			0.15,
			0.82
		)
		if _randf(rng) > clean_intercept_prob:
			var normal: Vector2 = diff.normalized() if dist_sq > 0.01 else Vector2.RIGHT
			physics.apply_deflection(normal, config.player_deflection_restitution, normal * 45.0, 55.0, config)
			control.release_to_loose(false)
			control.contest_lock_timer = 0.14
			player.set("pickup_block_timer", 0.18)
			return {"action": "deflected", "quality": 0.35}

	# 3. Standard Trap / Loose-Ball Recovery
	var res: Dictionary = control.attempt_trap(physics, player, attrs, config, false)
	if bool(res.get("trapped", false)):
		return {"action": "trapped", "quality": float(res.get("quality", 0.7))}
	return {"action": "none", "quality": 0.0}


## Resolves loose-ball recovery across all 22 active footballers, choosing the best
## eligible claimant (closest + agility/first_touch tie-breaker) so duplicate possession is impossible.
static func resolve_loose_ball_interactions(
	physics: BallPhysicsComponent,
	control: BallControlSystem,
	all_players: Array,
	last_touch_player: Node,
	pending_pass_sender: Node,
	last_kick_was_shot: bool,
	config: BallPhysicsConfig,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	if control.owner_player != null:
		return NO_LOOSE_OUT

	var best_player: Node = null
	var best_score: float = -INF
	var has_sender: bool = (pending_pass_sender != null and is_instance_valid(pending_pass_sender))
	var sender_tid: int = int(pending_pass_sender.get("team_id")) if has_sender else -1

	for item in all_players:
		var p: Node2D = item as Node2D
		if p == null or not is_instance_valid(p):
			continue
		if bool(p.get("is_substitute")) or p.get("is_dismissed") == true:
			continue
		if float(p.get("pickup_block_timer")) > 0.0 or float(p.get("stun_timer")) > 0.0:
			continue
		if control.contest_lock_timer > 0.0 and last_touch_player == p:
			continue

		var is_gk: bool = bool(p.get("is_goalkeeper"))
		var gk_h_bonus: float = 0.0
		var gk_r_bonus: float = 0.0
		if is_gk:
			var hb: Variant = p.get("dive_height_bonus")
			if hb is float or hb is int:
				gk_h_bonus = maxf(0.0, float(hb))
			var rb: Variant = p.get("dive_reach_bonus")
			if rb is float or rb is int:
				gk_r_bonus = maxf(0.0, float(rb))

		var max_h: float = (config.gk_reach_height + gk_h_bonus) if is_gk else config.trap_max_height
		if physics.height > max_h:
			continue

		var reach: float = (config.gk_trap_radius + gk_r_bonus) if is_gk else config.trap_radius
		if has_sender and pending_pass_sender != p and sender_tid == int(p.get("team_id")):
			reach += 6.0

		var dist_sq: float = p.global_position.distance_squared_to(physics.position)
		if dist_sq > reach * reach:
			continue

		var dist: float = sqrt(dist_sq)
		var agi: float = float(p.get("agility_attr"))
		var ft: float = float(p.get("first_touch_attr"))
		var score: float = (reach - dist) * 2.0 + (agi + ft) * 0.04
		if is_gk and last_kick_was_shot:
			score += 12.0
		if score > best_score:
			best_score = score
			best_player = p

	if best_player == null:
		return NO_LOOSE_OUT

	var opp_list: Array = []
	if bool(best_player.get("is_goalkeeper")):
		var gk_team: int = int(best_player.get("team_id"))
		for item in all_players:
			var op: Node = item as Node
			if op != null and is_instance_valid(op) and int(op.get("team_id")) != gk_team:
				opp_list.append(op)

	var outcome: Dictionary = evaluate_player_ball_contact(
		physics, control, best_player, last_touch_player, pending_pass_sender, last_kick_was_shot, config, rng, opp_list
	)
	if str(outcome.get("action", "none")) == "none":
		return NO_LOOSE_OUT
	outcome["player"] = best_player
	return outcome


static func _randf(rng: RandomNumberGenerator) -> float:
	if rng != null:
		return rng.randf()
	return randf()
