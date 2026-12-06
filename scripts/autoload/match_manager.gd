extends Node

## Autoload MatchManager: Tracks match lifecycle, clock, scoreboard,
## match events, and ensures single-application post-match rewards.

enum MatchState {
	IDLE,
	KICKOFF,
	PLAYING,
	GOAL_CELEBRATION,
	PAUSED,
	FULL_TIME,
	HALF_TIME,
	SET_PIECE
}

signal match_started(home_club: Dictionary, away_club: Dictionary)
signal score_changed(home_score: int, away_score: int)
signal time_updated(display_minute: int, remaining_seconds: float)
signal goal_scored(is_player_team: bool, scorer_name: String, assister_name: String)
signal match_state_changed(new_state: int)
signal half_time_reached()
signal match_finished(stats: MatchStats)

const DEFAULT_MATCH_DURATION: float = 90.0

var match_duration_seconds: float = DEFAULT_MATCH_DURATION
var elapsed_seconds: float = 0.0
var half_time_triggered: bool = false
var state: MatchState = MatchState.IDLE
var home_club: Dictionary = {}
var away_club: Dictionary = {}
var current_stats: MatchStats = null

var _match_counter: int = 0


func start_match(p_home_club: Dictionary, p_away_club: Dictionary, duration: float = DEFAULT_MATCH_DURATION) -> MatchStats:
	_match_counter += 1
	home_club = p_home_club.duplicate(true)
	away_club = p_away_club.duplicate(true)
	match_duration_seconds = maxf(15.0, duration)
	elapsed_seconds = 0.0
	half_time_triggered = false

	current_stats = MatchStats.new()
	current_stats.match_id = "match_%d_%d" % [Time.get_ticks_msec(), _match_counter]
	current_stats.started_match = true
	current_stats.minutes_played = 0
	current_stats.home_club_name = str(home_club.get("name", "Garuda Youth FC"))
	current_stats.home_short_name = str(home_club.get("short_name", "GYF"))
	current_stats.away_club_id = str(away_club.get("id", "opponent"))
	current_stats.away_club_name = str(away_club.get("name", "Persibaya United U19"))
	current_stats.away_short_name = str(away_club.get("short_name", "PBU"))

	set_state(MatchState.KICKOFF)
	match_started.emit(home_club, away_club)
	score_changed.emit(0, 0)
	time_updated.emit(0, match_duration_seconds)
	return current_stats


func set_state(new_state: MatchState) -> void:
	if state == new_state:
		return
	state = new_state
	match_state_changed.emit(int(state))


func advance_clock(delta: float) -> void:
	if state != MatchState.PLAYING or current_stats == null:
		return
	elapsed_seconds = minf(match_duration_seconds, elapsed_seconds + delta)
	var display_minute: int = clampi(int(floor((elapsed_seconds / match_duration_seconds) * 90.0)), 0, 90)
	if not current_stats.was_dismissed:
		current_stats.minutes_played = maxi(current_stats.minutes_played, display_minute)
	time_updated.emit(display_minute, maxf(0.0, match_duration_seconds - elapsed_seconds))
	if elapsed_seconds >= match_duration_seconds:
		finish_match()
	elif not half_time_triggered and elapsed_seconds >= match_duration_seconds * 0.5:
		half_time_triggered = true
		set_state(MatchState.HALF_TIME)
		AudioManager.play_sfx("whistle")
		half_time_reached.emit()


func record_goal(
	is_player_team: bool,
	scorer_name: String,
	scorer_is_user: bool,
	assister_name: String = "",
	assister_is_user: bool = false
) -> void:
	if current_stats == null or state == MatchState.FULL_TIME:
		return
	if is_player_team:
		current_stats.player_team_score += 1
		if scorer_is_user:
			current_stats.goals += 1
		if assister_is_user and not scorer_is_user:
			current_stats.assists += 1
	else:
		current_stats.opponent_team_score += 1

	AudioManager.play_sfx("goal")
	set_state(MatchState.GOAL_CELEBRATION)
	score_changed.emit(current_stats.player_team_score, current_stats.opponent_team_score)
	goal_scored.emit(is_player_team, scorer_name, assister_name)


func record_pass(is_user: bool, completed: bool = false) -> void:
	if current_stats == null or not is_user:
		return
	current_stats.passes += 1
	if completed:
		current_stats.successful_passes += 1


func record_pass_completed(is_user: bool) -> void:
	if current_stats == null or not is_user:
		return
	current_stats.successful_passes = mini(current_stats.passes, current_stats.successful_passes + 1)


func record_shot(is_user: bool, on_target: bool = false) -> void:
	if current_stats == null or not is_user:
		return
	current_stats.shots += 1
	if on_target:
		current_stats.shots_on_target += 1


func record_tackle(is_user: bool) -> void:
	if current_stats == null or not is_user:
		return
	current_stats.tackles += 1


func record_interception(is_user: bool) -> void:
	if current_stats == null or not is_user:
		return
	current_stats.interceptions += 1


func record_foul(is_user: bool, card_kind: String = "none", is_mistake: bool = false) -> void:
	if current_stats == null or not is_user:
		return
	current_stats.fouls_committed += 1
	if is_mistake:
		current_stats.mistakes += 1
	if card_kind == "yellow":
		current_stats.yellow_cards += 1
	elif card_kind == "second_yellow_red":
		current_stats.yellow_cards += 1
		current_stats.red_cards += 1
		current_stats.was_dismissed = true
		current_stats.dismissed_minute = maxi(1, current_stats.minutes_played)
	elif card_kind == "direct_red":
		current_stats.red_cards += 1
		current_stats.was_dismissed = true
		current_stats.dismissed_minute = maxi(1, current_stats.minutes_played)


func set_career_pro_appearance(started: bool, entry_minute: int = 0) -> void:
	if current_stats == null:
		return
	current_stats.started_match = started
	if not started and entry_minute > 0:
		current_stats.minutes_played = maxi(1, 90 - entry_minute)


func record_save(is_user: bool) -> void:
	if current_stats == null or not is_user:
		return
	current_stats.saves += 1


func finish_match() -> void:
	if current_stats == null or state == MatchState.FULL_TIME:
		return
	if not current_stats.was_dismissed and current_stats.minutes_played <= 0:
		current_stats.minutes_played = clampi(int(round((elapsed_seconds / maxf(1.0, match_duration_seconds)) * 90.0)), 1, 90)
	elif current_stats.was_dismissed and current_stats.dismissed_minute > 0:
		current_stats.minutes_played = current_stats.dismissed_minute
	current_stats.clean_sheet = (current_stats.opponent_team_score == 0 and current_stats.minutes_played >= 45)
	set_state(MatchState.FULL_TIME)
	AudioManager.play_sfx("whistle")
	apply_rewards_once()
	match_finished.emit(current_stats)


func apply_rewards_once() -> Dictionary:
	if current_stats == null:
		return {"ok": false, "error": "No match stats available."}
	return CareerManager.apply_match_result(current_stats)


func reset_match() -> void:
	state = MatchState.IDLE
	elapsed_seconds = 0.0
	half_time_triggered = false
	current_stats = null
