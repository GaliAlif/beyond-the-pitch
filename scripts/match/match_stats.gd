class_name MatchStats
extends RefCounted

## Tracks per-match statistics, rating calculation, and idempotent reward state.

var match_id: String = ""
var home_club_name: String = "Garuda Youth FC"
var home_short_name: String = "GYF"
var away_club_id: String = "persibaya_united"
var away_club_name: String = "Persibaya United U19"
var away_short_name: String = "PBU"

var player_team_score: int = 0
var opponent_team_score: int = 0

var started_match: bool = true
var minutes_played: int = 90
var goals: int = 0
var assists: int = 0
var passes: int = 0
var successful_passes: int = 0
var shots: int = 0
var shots_on_target: int = 0
var tackles: int = 0
var interceptions: int = 0
var saves: int = 0
var fouls_committed: int = 0
var yellow_cards: int = 0
var red_cards: int = 0
var was_dismissed: bool = false
var dismissed_minute: int = -1
var mistakes: int = 0
var clean_sheet: bool = false

var match_rating: float = 6.0
var rating_breakdown: Dictionary = {}
var xp_earned: int = 0
var money_earned: int = 0
var attribute_gains: Dictionary = {}
var form_delta: int = 0
var morale_delta: int = 0
var confidence_delta: int = 0
var reputation_delta: int = 0
var milestones_unlocked: Array = []
var levels_gained: Array[int] = []
var is_man_of_the_match: bool = false
var rewards_applied: bool = false


func get_pass_accuracy() -> float:
	if passes <= 0:
		return 0.0
	return (float(successful_passes) / float(passes)) * 100.0


func get_result_code() -> String:
	if player_team_score > opponent_team_score:
		return "WIN"
	if player_team_score < opponent_team_score:
		return "LOSS"
	return "DRAW"


func get_result_label() -> String:
	match get_result_code():
		"WIN":
			return "VICTORY"
		"LOSS":
			return "DEFEAT"
		_:
			return "DRAW"


func calculate_rating(player_position: String) -> float:
	clean_sheet = (opponent_team_score == 0 and minutes_played >= 45)
	var eval_res: Dictionary = MatchRatingSystem.evaluate(self, player_position)
	match_rating = float(eval_res.get("final_rating", 6.0))
	is_man_of_the_match = bool(eval_res.get("is_man_of_the_match", false))
	rating_breakdown = eval_res.get("breakdown", {}) as Dictionary
	return match_rating


func calculate_rewards(weekly_wage: int) -> void:
	var min_ratio: float = clampf(float(clampi(minutes_played, 0, 90)) / 90.0, 0.20, 1.0)
	var base_xp: int = int(round(35.0 * min_ratio))
	var rating_bonus_xp: int = int(round(maxf(0.0, match_rating - 5.5) * 18.0))
	var action_xp: int = goals * 20 + assists * 14 + tackles * 5 + interceptions * 6 + successful_passes * 2 + saves * 10
	var result_xp: int = 25 if get_result_code() == "WIN" else (10 if get_result_code() == "DRAW" else 5)
	var red_pen: int = 15 if (red_cards > 0 or was_dismissed) else 0
	xp_earned = clampi(base_xp + rating_bonus_xp + action_xp + result_xp - red_pen, 15, 320)

	var win_bonus: int = 90 if get_result_code() == "WIN" else (35 if get_result_code() == "DRAW" else 15)
	var motm_bonus: int = 50 if is_man_of_the_match else 0
	money_earned = maxi(25, int(round(float(weekly_wage) * 0.6))) + win_bonus + goals * 25 + assists * 15 + motm_bonus


func to_dict() -> Dictionary:
	return {
		"match_id": match_id,
		"home_club_name": home_club_name,
		"away_club_name": away_club_name,
		"player_team_score": player_team_score,
		"opponent_team_score": opponent_team_score,
		"started_match": started_match,
		"minutes_played": minutes_played,
		"goals": goals,
		"assists": assists,
		"passes": passes,
		"successful_passes": successful_passes,
		"shots": shots,
		"shots_on_target": shots_on_target,
		"tackles": tackles,
		"interceptions": interceptions,
		"saves": saves,
		"fouls_committed": fouls_committed,
		"yellow_cards": yellow_cards,
		"red_cards": red_cards,
		"was_dismissed": was_dismissed,
		"clean_sheet": clean_sheet,
		"match_rating": match_rating,
		"rating_breakdown": rating_breakdown.duplicate(true),
		"xp_earned": xp_earned,
		"money_earned": money_earned,
		"attribute_gains": attribute_gains.duplicate(true),
		"is_man_of_the_match": is_man_of_the_match,
		"rewards_applied": rewards_applied
	}
