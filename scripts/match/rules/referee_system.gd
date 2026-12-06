class_name RefereeSystem
extends RefCounted

## Phase 7 Modular Referee System.
## Manages deterministic foul evaluation, bounded referee decision delay,
## advantage rule & recall, whistle/stoppage events, yellow/second-yellow/direct-red cards,
## and player dismissal from active match rosters (preserving career save data).
## Pure, deterministic, autoload-free.

var pending_foul: Dictionary = {}
var decision_delay_timer: float = 0.0

var advantage_active: bool = false
var advantage_timer: float = 0.0
var advantage_team_id: int = -1
var advantage_origin_pos: Vector2 = PitchGeometry.CENTER_SPOT
var advantage_foul: Dictionary = {}

# Disciplinary records keyed by player_id String
var yellow_cards: Dictionary = {}        # player_id -> int
var red_cards: Dictionary = {}           # player_id -> bool
var dismissed_player_ids: Array[String] = []
var total_fouls_called: int = 0
var total_whistles: int = 0
var last_whistle_reason: String = ""
var last_card_event: Dictionary = {}
var last_step_usec: int = 0


func reset() -> void:
	pending_foul.clear()
	decision_delay_timer = 0.0
	advantage_active = false
	advantage_timer = 0.0
	advantage_team_id = -1
	advantage_origin_pos = PitchGeometry.CENTER_SPOT
	advantage_foul.clear()
	yellow_cards.clear()
	red_cards.clear()
	dismissed_player_ids.clear()
	total_fouls_called = 0
	total_whistles = 0
	last_whistle_reason = ""
	last_card_event.clear()
	last_step_usec = 0


func get_yellow_count(player_id: String) -> int:
	return int(yellow_cards.get(player_id, 0))


func is_player_dismissed(player_id: String) -> bool:
	return bool(red_cards.get(player_id, false)) or dismissed_player_ids.has(player_id)


func get_dismissed_count() -> int:
	return dismissed_player_ids.size()


## Evaluates a tackle challenge through FoulDetectionSystem and queues either:
## - Advantage (if fouled team retains possession on a non-red foul), or
## - Bounded decision delay -> Whistle stoppage.
func submit_tackle_challenge(
	challenger: Node,
	victim: Node,
	tackle_result: Dictionary,
	ball_pos: Vector2,
	ball_owner: Node,
	is_slide: bool,
	config: RefereeConfig = null
) -> Dictionary:
	var cfg: RefereeConfig = config if config != null else RefereeConfig.new()
	var foul: Dictionary = FoulDetectionSystem.evaluate_tackle_challenge(
		challenger, victim, tackle_result, ball_pos, is_slide, cfg
	)
	if not bool(foul.get("is_foul", false)):
		return {"event": "none", "foul": foul}

	var severity: float = float(foul.get("severity", 0.0))
	var awarded_team: int = int(foul.get("awarded_team_id", 0))
	var is_direct_red: bool = (severity >= cfg.direct_red_severity_threshold) or bool(foul.get("is_dangerous", false))

	# Check Advantage Rule: fouled team keeps ball cleanly & foul is NOT a direct red / penalty
	var fouled_team_keeps_ball: bool = (
		ball_owner != null
		and is_instance_valid(ball_owner)
		and int(ball_owner.get("team_id")) == awarded_team
		and not bool(foul.get("is_penalty", false))
		and not is_direct_red
	)

	if fouled_team_keeps_ball and not advantage_active:
		advantage_active = true
		advantage_timer = cfg.advantage_window_seconds
		advantage_team_id = awarded_team
		advantage_origin_pos = ball_pos
		advantage_foul = foul
		return {
			"event": "advantage_played",
			"foul": foul,
			"advantage_team_id": awarded_team
		}

	# Queue foul with bounded referee decision delay before whistle
	pending_foul = foul
	decision_delay_timer = cfg.decision_delay_seconds
	return {
		"event": "foul_queued",
		"foul": foul,
		"delay": decision_delay_timer
	}


## Steps active decision delay and advantage rule monitoring deterministically.
## Returns event dictionary: "none" | "whistle_foul" | "advantage_completed"
func step(
	delta: float,
	ball_pos: Vector2,
	ball_owner: Node,
	attack_dir_by_team: Dictionary,
	config: RefereeConfig = null
) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var cfg: RefereeConfig = config if config != null else RefereeConfig.new()
	var dt: float = clampf(delta, 0.0, 0.5) if (not is_nan(delta) and not is_inf(delta)) else 0.0

	# 1. Pending foul decision delay
	if not pending_foul.is_empty():
		decision_delay_timer = maxf(0.0, decision_delay_timer - dt)
		if decision_delay_timer <= 0.0:
			var resolved_foul: Dictionary = pending_foul.duplicate()
			pending_foul.clear()
			var ev: Dictionary = _finalize_foul_whistle(resolved_foul, cfg)
			last_step_usec = Time.get_ticks_usec() - t0
			return ev

	# 2. Advantage rule window evaluation
	if advantage_active:
		advantage_timer = maxf(0.0, advantage_timer - dt)
		var team_has_ball: bool = (
			ball_owner != null
			and is_instance_valid(ball_owner)
			and int(ball_owner.get("team_id")) == advantage_team_id
		)
		var opp_has_ball: bool = (
			ball_owner != null
			and is_instance_valid(ball_owner)
			and int(ball_owner.get("team_id")) != advantage_team_id
		)

		var atk_dir: float = float(attack_dir_by_team.get(advantage_team_id, 1 if advantage_team_id == 0 else -1))
		var forward_gain: float = (ball_pos.x - advantage_origin_pos.x) * atk_dir

		if opp_has_ball:
			# Advantage did not materialize — recall foul immediately!
			var recalled: Dictionary = advantage_foul.duplicate()
			recalled["recalled_from_advantage"] = true
			advantage_active = false
			advantage_foul.clear()
			var ev_recall: Dictionary = _finalize_foul_whistle(recalled, cfg)
			ev_recall["recalled_advantage"] = true
			last_step_usec = Time.get_ticks_usec() - t0
			return ev_recall

		if (team_has_ball and forward_gain >= cfg.advantage_min_gain_distance) or advantage_timer <= 0.0:
			# Advantage succeeded — play continues! Record deferred yellow card if severity warranted one.
			var completed_foul: Dictionary = advantage_foul.duplicate()
			advantage_active = false
			advantage_foul.clear()
			var deferred_card: Dictionary = {}
			if float(completed_foul.get("severity", 0.0)) >= cfg.yellow_card_severity_threshold:
				deferred_card = issue_card(completed_foul.get("offender", null) as Node, "yellow", str(completed_foul.get("reason", "advantage_foul")))
			last_step_usec = Time.get_ticks_usec() - t0
			return {
				"event": "advantage_completed",
				"foul": completed_foul,
				"card": deferred_card
			}

	last_step_usec = Time.get_ticks_usec() - t0
	return {"event": "none"}


func _finalize_foul_whistle(foul: Dictionary, cfg: RefereeConfig) -> Dictionary:
	total_fouls_called += 1
	total_whistles += 1
	last_whistle_reason = str(foul.get("foul_type", "foul"))

	var offender: Node = foul.get("offender", null) as Node
	var severity: float = float(foul.get("severity", 0.0))
	var is_dangerous: bool = bool(foul.get("is_dangerous", false))

	var card_ev: Dictionary = {"card": "none", "dismissed": false, "offender": offender}
	if severity >= cfg.direct_red_severity_threshold or is_dangerous:
		card_ev = issue_card(offender, "direct_red", str(foul.get("reason", "dangerous_tackle")))
	elif severity >= cfg.yellow_card_severity_threshold:
		card_ev = issue_card(offender, "yellow", str(foul.get("reason", "reckless_foul")))

	var is_pen: bool = bool(foul.get("is_penalty", false))
	var is_direct: bool = bool(foul.get("is_direct_free_kick", true))
	var restart_type: String = "penalty" if is_pen else ("direct_free_kick" if is_direct else "indirect_free_kick")
	var restart_state: int = MatchRulesSystem.FlowState.PENALTY if is_pen else MatchRulesSystem.FlowState.FREE_KICK

	return {
		"event": "whistle_foul",
		"foul": foul,
		"card": card_ev,
		"restart_type": restart_type,
		"restart_state": restart_state,
		"awarded_team_id": int(foul.get("awarded_team_id", 0)),
		"spot": foul.get("spot", PitchGeometry.CENTER_SPOT) as Vector2
	}


## Issues a yellow or direct red card deterministically; second yellow automatically upgrades to red & dismissal.
func issue_card(player: Node, card_kind: String, reason: String = "") -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {"card": "none", "dismissed": false, "player_id": "", "reason": "invalid_player"}

	var pid: String = _get_player_key(player)
	var prev_yellows: int = get_yellow_count(pid)
	var final_card: String = "none"
	var dismissed: bool = false

	if card_kind == "direct_red":
		red_cards[pid] = true
		if not dismissed_player_ids.has(pid):
			dismissed_player_ids.append(pid)
		final_card = "direct_red"
		dismissed = true
	elif card_kind == "yellow":
		var next_y: int = prev_yellows + 1
		yellow_cards[pid] = next_y
		if next_y >= 2:
			red_cards[pid] = true
			if not dismissed_player_ids.has(pid):
				dismissed_player_ids.append(pid)
			final_card = "second_yellow_red"
			dismissed = true
		else:
			final_card = "yellow"
			dismissed = false

	# Update runtime-only visual/match card state on footballer node (never mutates PlayerData / SaveManager)
	if player.get("yellow_cards_received") != null:
		player.set("yellow_cards_received", get_yellow_count(pid))
	if dismissed and player.get("has_red_card") != null:
		player.set("has_red_card", true)
	if player.has_method("trigger_action_feedback"):
		var tag: String = "RED_CARD" if dismissed else ("YELLOW_CARD" if final_card == "yellow" else "")
		if not tag.is_empty():
			player.call("trigger_action_feedback", tag, 0.95)

	last_card_event = {
		"card": final_card,
		"dismissed": dismissed,
		"player": player,
		"player_id": pid,
		"player_name": str(player.get("display_name")) if player.get("display_name") != null else pid,
		"yellow_count": get_yellow_count(pid),
		"reason": reason
	}
	return last_card_event


## Removes a dismissed player cleanly from active match arrays without modifying CareerManager or SaveManager.
func apply_player_dismissal(
	player: Node,
	all_players: Array,
	home_players: Array,
	away_players: Array
) -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {"ok": false, "reason": "invalid_player"}

	var pid: String = _get_player_key(player)
	if not dismissed_player_ids.has(pid):
		dismissed_player_ids.append(pid)
	red_cards[pid] = true

	if player.has_method("mark_dismissed"):
		player.call("mark_dismissed")
	else:
		if player.get("is_dismissed") != null:
			player.set("is_dismissed", true)
		if player is Node2D:
			(player as Node2D).visible = false

	all_players.erase(player)
	home_players.erase(player)
	away_players.erase(player)

	return {
		"ok": true,
		"player_id": pid,
		"team_id": int(player.get("team_id")),
		"remaining_home": home_players.size(),
		"remaining_away": away_players.size(),
		"remaining_total": all_players.size()
	}


func record_whistle(reason: String) -> void:
	total_whistles += 1
	last_whistle_reason = reason


static func _get_player_key(player: Node) -> String:
	var pid_raw: Variant = player.get("player_id")
	if pid_raw is String and not (pid_raw as String).is_empty():
		return pid_raw as String
	return "node_%d" % player.get_instance_id()
