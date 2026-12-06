class_name TacticalMinimap
extends Control

## Lightweight 16-bit tactical radar displaying all 22 active footballers,
## ball location, user-controlled indicator, goals, and pitch markings.

const PADDING: float = 8.0
const COLOR_BG: Color = Color(0.055, 0.095, 0.165, 0.84)
const COLOR_BORDER: Color = Color(0.455, 0.686, 0.922, 0.92)
const COLOR_PITCH: Color = Color(0.118, 0.365, 0.188, 0.92)
const COLOR_LINE: Color = Color(0.88, 0.95, 0.90, 0.65)
const COLOR_HOME: Color = Color(0.95, 0.28, 0.28, 1.0)
const COLOR_AWAY: Color = Color(0.28, 0.66, 1.0, 1.0)
const COLOR_GK_RING: Color = Color(0.98, 0.78, 0.18, 1.0)
const COLOR_USER: Color = Color(1.0, 0.90, 0.26, 1.0)
const COLOR_BALL: Color = Color(1.0, 1.0, 1.0, 1.0)

var _players: Array[MatchFootballer] = []
var _ball: MatchBall = null
var _redraw_accum: float = 0.0
const REDRAW_INTERVAL: float = 1.0 / 20.0 # 20 Hz radar refresh for crisp readability & low CPU/GPU overhead


func bind_match_entities(players: Array[MatchFootballer], ball: MatchBall) -> void:
	_players = players
	_ball = ball
	queue_redraw()


func _process(delta: float) -> void:
	_redraw_accum += delta
	if _redraw_accum >= REDRAW_INTERVAL:
		_redraw_accum = 0.0
		queue_redraw()


func get_inner_pitch_rect() -> Rect2:
	return Rect2(
		PADDING,
		PADDING,
		maxf(20.0, size.x - PADDING * 2.0),
		maxf(20.0, size.y - PADDING * 2.0)
	)


func map_world_to_minimap(world_pos: Vector2) -> Vector2:
	var norm: Vector2 = PitchGeometry.world_to_normalized(world_pos)
	var inner: Rect2 = get_inner_pitch_rect()
	return Vector2(
		inner.position.x + norm.x * inner.size.x,
		inner.position.y + norm.y * inner.size.y
	)


func get_mapped_player_count() -> int:
	var count: int = 0
	for p in _players:
		if is_instance_valid(p) and not p.is_substitute and not p.is_dismissed:
			count += 1
	return count


func has_user_indicator() -> bool:
	for p in _players:
		if is_instance_valid(p) and (p.is_user_controlled or p.is_career_pro):
			return true
	return false


func _draw() -> void:
	var full_rect := Rect2(Vector2.ZERO, size)
	var inner: Rect2 = get_inner_pitch_rect()

	# Panel backdrop & retro pixel border
	draw_rect(full_rect, COLOR_BG, true)
	draw_rect(full_rect, COLOR_BORDER, false, 2.0)

	# Pitch turf & markings
	draw_rect(inner, COLOR_PITCH, true)
	draw_rect(inner, COLOR_LINE, false, 1.5)

	var mid_x: float = inner.position.x + inner.size.x * 0.5
	var mid_y: float = inner.position.y + inner.size.y * 0.5
	draw_line(Vector2(mid_x, inner.position.y), Vector2(mid_x, inner.end.y), COLOR_LINE, 1.0)
	draw_arc(Vector2(mid_x, mid_y), inner.size.y * 0.14, 0.0, TAU, 20, COLOR_LINE, 1.0)

	# Penalty boxes
	var pen_w: float = inner.size.x * (PitchGeometry.PENALTY_AREA_WIDTH / PitchGeometry.PITCH_WIDTH)
	var pen_h: float = inner.size.y * (PitchGeometry.PENALTY_AREA_HEIGHT / PitchGeometry.PITCH_HEIGHT)
	draw_rect(Rect2(inner.position.x, mid_y - pen_h * 0.5, pen_w, pen_h), COLOR_LINE, false, 1.0)
	draw_rect(Rect2(inner.end.x - pen_w, mid_y - pen_h * 0.5, pen_w, pen_h), COLOR_LINE, false, 1.0)

	# Goal markers
	var goal_h: float = inner.size.y * (PitchGeometry.GOAL_WIDTH / PitchGeometry.PITCH_HEIGHT)
	draw_rect(Rect2(inner.position.x - 4.0, mid_y - goal_h * 0.5, 4.0, goal_h), Color.WHITE, true)
	draw_rect(Rect2(inner.end.x, mid_y - goal_h * 0.5, 4.0, goal_h), Color.WHITE, true)

	# Draw all active players (user player drawn last so it always pops on top)
	var user_dot_pos: Vector2 = Vector2(-1.0, -1.0)
	for p in _players:
		if not is_instance_valid(p) or p.is_substitute or p.is_dismissed:
			continue
		var pt: Vector2 = map_world_to_minimap(p.global_position)
		if p.is_user_controlled:
			user_dot_pos = pt
			continue
		var col: Color = COLOR_HOME if p.team_id == 0 else COLOR_AWAY
		draw_circle(pt, 3.4, col)
		if p.is_goalkeeper:
			draw_arc(pt, 4.2, 0.0, TAU, 12, COLOR_GK_RING, 1.3)

	if user_dot_pos.x >= 0.0:
		draw_arc(user_dot_pos, 5.6, 0.0, TAU, 14, COLOR_USER, 1.6)
		draw_circle(user_dot_pos, 3.6, COLOR_USER)

	# Draw ball
	if _ball != null and is_instance_valid(_ball):
		var b_pt: Vector2 = map_world_to_minimap(_ball.global_position)
		draw_circle(b_pt, 3.6, Color(0.05, 0.08, 0.12, 1.0))
		draw_circle(b_pt, 2.6, COLOR_BALL)
