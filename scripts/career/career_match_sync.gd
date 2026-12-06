class_name CareerMatchSync
extends RefCounted

## Phase 10 Single Authoritative Post-Match -> Career Synchronization Pipeline.
## Coordinates idempotent match reward processing (persisted in PlayerData.applied_match_ids),
## MatchRatingSystem, PlayerDevelopmentSystem, CareerProgressionSystem, and calendar rollover.
## Pure, deterministic, autoload-free.

const WEEKS_PER_SEASON: int = 20

static var last_sync_usec: int = 0


static func sync_match_to_career(
	player: PlayerData,
	stats: MatchStats,
	club: Dictionary
) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	if player == null or stats == null:
		last_sync_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "error": "Invalid player or match stats."}

	# Persistent + in-object idempotency guard (survives reloads and duplicate callbacks!)
	if stats.rewards_applied or player.has_applied_match(stats.match_id):
		last_sync_usec = Time.get_ticks_usec() - t0
		return {"ok": false, "already_applied": true}

	stats.rewards_applied = true
	player.record_applied_match(stats.match_id)

	# Ensure clean_sheet & minutes_played are finalized cleanly
	if stats.minutes_played <= 0:
		stats.minutes_played = 90
	stats.clean_sheet = (stats.opponent_team_score == 0 and stats.minutes_played >= 45)

	# 1. Transparent Position-Aware Rating
	var rating_info: Dictionary = MatchRatingSystem.evaluate(stats, player.position)
	stats.match_rating = float(rating_info.get("final_rating", 6.0))
	stats.is_man_of_the_match = bool(rating_info.get("is_man_of_the_match", false))
	stats.rating_breakdown = rating_info.get("breakdown", {}) as Dictionary

	# 2. Bounded Player Development (XP, Money, Fatigue/Energy, Form/Morale, Position Attrs)
	var weekly_wage: int = int(club.get("weekly_wage", 150))
	var dev: Dictionary = PlayerDevelopmentSystem.evaluate_match_development(player, stats, weekly_wage)
	stats.xp_earned = int(dev.get("xp_earned", 35))
	stats.money_earned = int(dev.get("money_earned", 50))
	stats.attribute_gains = PlayerDevelopmentSystem.apply_bounded_attribute_gains(
		player, dev.get("attribute_gains", {}) as Dictionary
	)
	stats.form_delta = int(dev.get("form_delta", 0))
	stats.morale_delta = int(dev.get("morale_delta", 0))

	# 3. Accumulate Career Pro Statistics (single authoritative write)
	player.matches_played += 1
	if stats.started_match:
		player.starts += 1
	else:
		player.sub_appearances += 1
	player.minutes_played += clampi(stats.minutes_played, 0, 90)

	match stats.get_result_code():
		"WIN":
			player.wins += 1
		"DRAW":
			player.draws += 1
		"LOSS":
			player.losses += 1

	player.goals += stats.goals
	player.assists += stats.assists
	player.passes_attempted += stats.passes
	player.passes_completed += stats.successful_passes
	player.shots += stats.shots
	player.shots_on_target += stats.shots_on_target
	player.tackles += stats.tackles
	player.career_interceptions += stats.interceptions
	player.saves += stats.saves
	if stats.clean_sheet:
		player.clean_sheets += 1
	player.fouls_committed += stats.fouls_committed
	player.yellow_cards += stats.yellow_cards
	player.red_cards += stats.red_cards
	player.total_rating_sum += stats.match_rating
	if stats.match_rating > player.best_match_rating:
		player.best_match_rating = stats.match_rating
	if stats.is_man_of_the_match:
		player.man_of_the_match_awards += 1

	# 4. Energy, Fatigue, Form, Morale, Money, XP
	player.energy = maxi(0, player.energy - int(dev.get("energy_cost", 24)))
	player.fatigue = mini(100, player.fatigue + int(dev.get("fatigue_gain", 16)))
	player.form = clampi(player.form + stats.form_delta, 0, 100)
	player.morale = clampi(player.morale + stats.morale_delta, 0, 100)
	player.money += stats.money_earned

	# 5. Career Progression, Squad Status, Club Objectives & Milestones
	var prog: Dictionary = CareerProgressionSystem.apply_post_match_progression(player, stats, club)
	stats.confidence_delta = int(prog.get("confidence_delta", 0))
	stats.reputation_delta = int(prog.get("reputation_delta", 0))
	stats.milestones_unlocked = prog.get("milestones_unlocked", []) as Array

	var total_xp: int = stats.xp_earned + int(prog.get("objective_bonus_xp", 0))
	stats.levels_gained = player.add_xp(total_xp)

	# 6. Calendar Week & Season Rollover
	var new_season_started: bool = false
	player.week += 1
	if player.week > WEEKS_PER_SEASON:
		player.week = 1
		player.season += 1
		player.age += 1
		player.club_objective = CareerProgressionSystem.create_season_objective(player, club)
		new_season_started = true

	last_sync_usec = Time.get_ticks_usec() - t0
	return {
		"ok": true,
		"xp_earned": stats.xp_earned,
		"objective_bonus_xp": int(prog.get("objective_bonus_xp", 0)),
		"money_earned": stats.money_earned,
		"objective_bonus_money": int(prog.get("objective_bonus_money", 0)),
		"levels_gained": stats.levels_gained,
		"match_rating": stats.match_rating,
		"rating_breakdown": stats.rating_breakdown,
		"attribute_gains": stats.attribute_gains,
		"form_delta": stats.form_delta,
		"morale_delta": stats.morale_delta,
		"confidence_delta": stats.confidence_delta,
		"reputation_delta": stats.reputation_delta,
		"squad_status": player.squad_status,
		"squad_promoted": bool(prog.get("squad_promoted", false)),
		"milestones_unlocked": stats.milestones_unlocked,
		"new_season_started": new_season_started,
		"new_overall": player.calculate_overall(),
		"sync_usec": last_sync_usec
	}
