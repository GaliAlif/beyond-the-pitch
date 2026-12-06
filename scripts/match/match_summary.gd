extends Control

## Post-Match Summary scene: Displays match score, rating, detailed stats,
## and earned career XP/Money/Level progression before returning to the Career Dashboard.

@onready var _result_label: Label = $Center/SummaryPanel/VBox/ResultLabel
@onready var _score_label: Label = $Center/SummaryPanel/VBox/ScoreLabel
@onready var _rating_value_label: Label = $Center/SummaryPanel/VBox/RatingPanel/RatingHBox/RatingValueLabel
@onready var _motm_label: Label = $Center/SummaryPanel/VBox/RatingPanel/RatingHBox/MotmLabel
@onready var _stats_grid_label: Label = $Center/SummaryPanel/VBox/StatsPanel/StatsGridLabel
@onready var _rewards_label: Label = $Center/SummaryPanel/VBox/RewardsPanel/RewardsLabel
@onready var _continue_btn: Button = $Center/SummaryPanel/VBox/ContinueBtn


func _ready() -> void:
	_continue_btn.pressed.connect(_on_continue_pressed)

	if MatchManager.current_stats == null or not CareerManager.has_active_career():
		GameManager.go_to_career_dashboard()
		return

	# Ensure rewards are applied safely (strictly idempotent: only applied once!)
	MatchManager.apply_rewards_once()
	_populate_summary(MatchManager.current_stats, CareerManager.player)
	AudioManager.play_bgm("menu")


func _populate_summary(stats: MatchStats, p: PlayerData) -> void:
	var result_text: String = stats.get_result_label()
	_result_label.text = "FULL TIME  •  %s" % result_text
	match stats.get_result_code():
		"WIN":
			_result_label.add_theme_color_override("font_color", Color(0.32, 0.94, 0.56))
		"LOSS":
			_result_label.add_theme_color_override("font_color", Color(0.98, 0.45, 0.45))
		_:
			_result_label.add_theme_color_override("font_color", Color(0.98, 0.84, 0.30))

	_score_label.text = "%s   %d  -  %d   %s" % [
		stats.home_club_name,
		stats.player_team_score,
		stats.opponent_team_score,
		stats.away_club_name
	]

	_rating_value_label.text = "%.1f / 10.0" % stats.match_rating
	if stats.match_rating >= 8.0:
		_rating_value_label.add_theme_color_override("font_color", Color(0.26, 0.95, 0.56))
	elif stats.match_rating >= 6.5:
		_rating_value_label.add_theme_color_override("font_color", Color(0.45, 0.82, 1.0))
	else:
		_rating_value_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.30))

	var role_lbl: String = "STARTER" if stats.started_match else "SUB"
	var cs_tag: String = "   •   CLEAN SHEET" if stats.clean_sheet else ""
	_motm_label.text = ("★ MAN OF THE MATCH! (%s • %d')" % [role_lbl, stats.minutes_played]) if stats.is_man_of_the_match else ("MATCH RATING (%s • %d'%s)" % [role_lbl, stats.minutes_played, cs_tag])

	var cards_txt: String = "Y:%d R:%d" % [stats.yellow_cards, stats.red_cards]
	_stats_grid_label.text = (
		"GOALS: %d     ASSISTS: %d     SHOTS: %d (%d ON TARGET)     PASSES: %d/%d (%.0f%%)\n"
		+ "TACKLES: %d     INTERCEPTIONS: %d     SAVES: %d     FOULS: %d     CARDS: %s"
	) % [
		stats.goals,
		stats.assists,
		stats.shots,
		stats.shots_on_target,
		stats.successful_passes,
		stats.passes,
		stats.get_pass_accuracy(),
		stats.tackles,
		stats.interceptions,
		stats.saves,
		stats.fouls_committed,
		cards_txt
	]

	var reward_lines: PackedStringArray = PackedStringArray()
	reward_lines.append("XP EARNED: +%d XP   |   WAGE & BONUS: +$%d   |   ROLE: %s" % [
		stats.xp_earned, stats.money_earned, p.squad_status
	])
	reward_lines.append("CAREER: LV.%d (%d/%d XP)  •  OVR %d / POT %d  •  CONF %d%% (%+d)  •  REP %d (%+d)" % [
		p.level, p.xp, p.xp_to_next_level, p.calculate_overall(), p.potential,
		p.manager_confidence, stats.confidence_delta, p.reputation, stats.reputation_delta
	])
	reward_lines.append("CONDITION: FORM %d (%+d)  •  MORALE %d (%+d)  •  ENERGY %d/%d  •  MONEY $%d" % [
		p.form, stats.form_delta, p.morale, stats.morale_delta, p.energy, p.max_energy, p.money
	])

	if not stats.attribute_gains.is_empty():
		var gain_parts: PackedStringArray = PackedStringArray()
		for k in stats.attribute_gains.keys():
			var d: int = int(stats.attribute_gains[k])
			if d > 0:
				gain_parts.append("+%d %s" % [d, str(PlayerData.ATTRIBUTE_LABELS.get(k, k))])
		if not gain_parts.is_empty():
			reward_lines.append("MATCH GROWTH: %s" % ", ".join(gain_parts))

	if not stats.levels_gained.is_empty():
		reward_lines.append("★ LEVEL UP! Reached Level %d (+1 Composure, +1 Decisions, +15 Energy)!" % int(stats.levels_gained[stats.levels_gained.size() - 1]))

	if not stats.milestones_unlocked.is_empty():
		var ms_titles: PackedStringArray = PackedStringArray()
		for ms in stats.milestones_unlocked:
			if ms is Dictionary:
				ms_titles.append(str((ms as Dictionary).get("title", "Milestone")))
		if not ms_titles.is_empty():
			reward_lines.append("★ MILESTONE UNLOCKED: %s" % " • ".join(ms_titles))

	reward_lines.append("Career automatically saved (save_version = 1).")
	_rewards_label.text = "\n".join(reward_lines)


func _on_continue_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	MatchManager.reset_match()
	GameManager.go_to_career_dashboard()
