class_name CareerProgressionSystem
extends RefCounted

## Phase 10 Career Progression, Squad Status, Club Objectives & Milestones System.
## Evaluates manager confidence, player reputation, squad status hierarchy
## (Starting XI competition), season club objectives, and milestone unlocks.
## Pure, deterministic, autoload-free.

const SQUAD_TIERS: Array[Dictionary] = [
	{"name": "Youth Prospect", "min_conf": 0, "min_ovr": 0, "starter_prob": 0.45},
	{"name": "Rotation", "min_conf": 48, "min_ovr": 58, "starter_prob": 0.70},
	{"name": "First Team Regular", "min_conf": 64, "min_ovr": 62, "starter_prob": 0.90},
	{"name": "Key Starter", "min_conf": 78, "min_ovr": 68, "starter_prob": 1.00},
	{"name": "Club Star", "min_conf": 88, "min_ovr": 74, "starter_prob": 1.00}
]


static func create_season_objective(player: PlayerData, club: Dictionary = {}) -> Dictionary:
	var pos: String = player.position if player != null else "ST"
	var season_num: int = player.season if player != null else 1
	var club_tier: int = int(club.get("tier", 1))
	var bucket: String = MatchRatingSystem.get_role_bucket(pos)

	match bucket:
		"FWD":
			var target_g: int = 3 + mini(6, season_num + club_tier - 1)
			return {
				"id": "season_%d_goals" % season_num,
				"title": "Score %d Goals This Season" % target_g,
				"metric": "goals",
				"target": target_g,
				"baseline": player.goals if player != null else 0,
				"reward_xp": 80,
				"reward_money": 200,
				"completed": false
			}
		"MID":
			var target_ga: int = 3 + mini(5, season_num + club_tier - 1)
			return {
				"id": "season_%d_contrib" % season_num,
				"title": "Record %d Goals + Assists" % target_ga,
				"metric": "goal_contributions",
				"target": target_ga,
				"baseline": (player.goals + player.assists) if player != null else 0,
				"reward_xp": 80,
				"reward_money": 200,
				"completed": false
			}
		"GK":
			var target_cs: int = 2 + mini(4, season_num)
			return {
				"id": "season_%d_cleansheets" % season_num,
				"title": "Keep %d Clean Sheets" % target_cs,
				"metric": "clean_sheets",
				"target": target_cs,
				"baseline": player.clean_sheets if player != null else 0,
				"reward_xp": 85,
				"reward_money": 220,
				"completed": false
			}
		_:
			var target_def: int = 8 + mini(10, season_num * 2)
			return {
				"id": "season_%d_defensive" % season_num,
				"title": "Make %d Tackles + Interceptions" % target_def,
				"metric": "defensive_actions",
				"target": target_def,
				"baseline": (player.tackles + player.career_interceptions) if player != null else 0,
				"reward_xp": 80,
				"reward_money": 200,
				"completed": false
			}


static func get_objective_progress(player: PlayerData, objective: Dictionary) -> int:
	if player == null or objective.is_empty():
		return 0
	var baseline: int = int(objective.get("baseline", 0))
	var metric: String = str(objective.get("metric", "goals"))
	var current_val: int = 0
	match metric:
		"goals":
			current_val = player.goals
		"goal_contributions":
			current_val = player.goals + player.assists
		"clean_sheets":
			current_val = player.clean_sheets
		"defensive_actions":
			current_val = player.tackles + player.career_interceptions
		_:
			current_val = player.matches_played
	return maxi(0, current_val - baseline)


static func compute_squad_status(player: PlayerData) -> String:
	if player == null:
		return "Youth Prospect"
	var ovr: int = player.calculate_overall()
	var conf: int = player.manager_confidence
	var chosen: String = "Youth Prospect"
	for tier in SQUAD_TIERS:
		if conf >= int(tier["min_conf"]) and ovr >= int(tier["min_ovr"]):
			chosen = str(tier["name"])
	return chosen


## Evaluates post-match changes to manager confidence, reputation, squad status,
## season objective completion, and milestone unlocks.
static func apply_post_match_progression(
	player: PlayerData,
	stats: MatchStats,
	club: Dictionary = {}
) -> Dictionary:
	if player == null or stats == null:
		return {
			"confidence_delta": 0,
			"reputation_delta": 0,
			"old_squad_status": "",
			"new_squad_status": "",
			"milestones_unlocked": [],
			"objective_completed": false
		}

	# 1. Manager Confidence delta
	var conf_delta: int = int(round((stats.match_rating - 6.2) * 3.5))
	if stats.get_result_code() == "WIN":
		conf_delta += 2
	elif stats.get_result_code() == "LOSS":
		conf_delta -= 2
	if stats.is_man_of_the_match:
		conf_delta += 4
	if stats.was_dismissed:
		conf_delta -= 10
	conf_delta = clampi(conf_delta, -15, 12)

	var prev_conf: int = player.manager_confidence
	player.manager_confidence = clampi(player.manager_confidence + conf_delta, 0, 100)
	var actual_conf_delta: int = player.manager_confidence - prev_conf

	# 2. Player Reputation delta
	var rep_delta: int = 0
	if stats.match_rating >= 7.0:
		rep_delta += int(round((stats.match_rating - 6.6) * 2.5))
	elif stats.match_rating <= 5.0:
		rep_delta -= 2
	rep_delta += stats.goals * 2 + stats.assists * 1
	if stats.is_man_of_the_match:
		rep_delta += 4
	if stats.clean_sheet and player.position in ["GK", "CB", "LB", "RB", "CDM"] and stats.minutes_played >= 45:
		rep_delta += 2
	if stats.was_dismissed:
		rep_delta -= 4
	rep_delta = clampi(rep_delta, -8, 12)

	var prev_rep: int = player.reputation
	player.reputation = clampi(player.reputation + rep_delta, 0, 100)
	var actual_rep_delta: int = player.reputation - prev_rep

	# 3. Squad Status promotion/demotion
	var old_status: String = player.squad_status
	var new_status: String = compute_squad_status(player)
	player.squad_status = new_status

	# 4. Season Club Objective check
	if player.club_objective.is_empty():
		player.club_objective = create_season_objective(player, club)
	var obj_completed_now: bool = false
	var obj_bonus_xp: int = 0
	var obj_bonus_money: int = 0
	if not bool(player.club_objective.get("completed", false)):
		var prog: int = get_objective_progress(player, player.club_objective)
		var target: int = maxi(1, int(player.club_objective.get("target", 1)))
		if prog >= target:
			player.club_objective["completed"] = true
			obj_completed_now = true
			obj_bonus_xp = int(player.club_objective.get("reward_xp", 80))
			obj_bonus_money = int(player.club_objective.get("reward_money", 200))
			player.money += obj_bonus_money
			player.manager_confidence = clampi(player.manager_confidence + 8, 0, 100)
			player.reputation = clampi(player.reputation + 5, 0, 100)

	# 5. Career Milestones evaluation (idempotent via player.unlocked_milestones)
	var unlocked_now: Array[Dictionary] = []
	_try_unlock(player, unlocked_now, "first_appearance", "Career Debut", "Made your first competitive appearance!", player.matches_played >= 1)
	_try_unlock(player, unlocked_now, "first_goal", "First Career Goal", "Scored your maiden competitive goal!", player.goals >= 1)
	_try_unlock(player, unlocked_now, "first_assist", "First Career Assist", "Set up a teammate for a goal!", player.assists >= 1)
	_try_unlock(player, unlocked_now, "first_motm", "Man of the Match", "Earned your first Man of the Match award!", player.man_of_the_match_awards >= 1)
	_try_unlock(player, unlocked_now, "first_clean_sheet", "Clean Sheet", "Helped lock down a shutout!", player.clean_sheets >= 1)
	_try_unlock(player, unlocked_now, "five_goals", "5 Career Goals", "Reached 5 career goals!", player.goals >= 5)
	_try_unlock(player, unlocked_now, "ten_appearances", "10 Appearances", "Reached 10 career matches played!", player.matches_played >= 10)
	_try_unlock(player, unlocked_now, "masterclass_9", "9.0+ Masterclass", "Delivered a 9.0+ match rating!", stats.match_rating >= 9.0)
	_try_unlock(player, unlocked_now, "starting_xi_earned", "First Team Regular", "Earned First Team Regular status with the manager!", new_status in ["First Team Regular", "Key Starter", "Club Star"])
	if obj_completed_now:
		_try_unlock(player, unlocked_now, str(player.club_objective.get("id", "club_objective")), "Club Objective Complete", "Completed: %s (+%d XP, +$%d)" % [str(player.club_objective.get("title", "Objective")), obj_bonus_xp, obj_bonus_money], true)

	return {
		"confidence_delta": actual_conf_delta,
		"reputation_delta": actual_rep_delta,
		"old_squad_status": old_status,
		"new_squad_status": new_status,
		"squad_promoted": old_status != new_status,
		"milestones_unlocked": unlocked_now,
		"objective_completed": obj_completed_now,
		"objective_bonus_xp": obj_bonus_xp,
		"objective_bonus_money": obj_bonus_money
	}


static func _try_unlock(
	player: PlayerData,
	out_list: Array[Dictionary],
	milestone_id: String,
	title: String,
	description: String,
	condition: bool
) -> void:
	if not condition:
		return
	if player.unlocked_milestones.has(milestone_id):
		return
	player.unlocked_milestones.append(milestone_id)
	out_list.append({
		"id": milestone_id,
		"title": title,
		"description": description
	})
