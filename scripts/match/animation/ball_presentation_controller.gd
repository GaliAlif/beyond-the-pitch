class_name BallPresentationController
extends RefCounted

## Phase 9 Ball Presentation Controller.
## Pure visual presentation layer for MatchBall:
## - Visual roll/spin rotation & 2.5D altitude lift/scale
## - Ground contact shadow & aerial shadow separation
## - Kick impact shockwave bursts (pass / power shot / finesse / lofted)
## - Turf bounce dust rings
## - Post & crossbar metallic spark / clang rings
## - Goal-net impact celebration burst
## - Subtle motion trails for fast passes & powerful/curling shots
## NEVER modifies BallPhysicsComponent or gameplay authority.

const MAX_TRAIL_POINTS: int = 10
const MAX_BURSTS: int = 8
const ELLIPSE_SEGS: int = 14

static var _unit_ellipse_x: PackedFloat32Array = PackedFloat32Array()
static var _unit_ellipse_y: PackedFloat32Array = PackedFloat32Array()
var _shadow_pts: PackedVector2Array = PackedVector2Array()

var trail_points: Array[Vector2] = []
var trail_heights: Array[float] = []
var bursts: Array[Dictionary] = []

var visual_altitude_offset: float = 0.0
var visual_scale: float = 1.0
var visual_rotation: float = 0.0
var shadow_rx: float = 9.5
var shadow_ry: float = 5.0
var shadow_alpha: float = 0.46
var shadow_offset: Vector2 = Vector2(0.0, 6.0)

var last_fx_event: String = ""
var total_fx_triggered: int = 0


func reset() -> void:
	trail_points.clear()
	trail_heights.clear()
	bursts.clear()
	visual_altitude_offset = 0.0
	visual_scale = 1.0
	visual_rotation = 0.0
	shadow_rx = 9.5
	shadow_ry = 5.0
	shadow_alpha = 0.46
	shadow_offset = Vector2(0.0, 6.0)
	last_fx_event = ""


func step(
	delta: float,
	ball_pos: Vector2,
	velocity: Vector2,
	height: float,
	spin: Vector3,
	is_airborne: bool,
	physics_visual_rotation: float,
	last_kick_was_shot: bool
) -> void:
	var dt: float = clampf(delta, 0.0, 0.1) if (not is_nan(delta) and not is_inf(delta)) else 0.0
	var spd: float = velocity.length()

	# 2.5D visual altitude, scale, rotation & aerial shadow separation
	visual_altitude_offset = -height * 0.58
	visual_scale = 1.0 + clampf(height / 185.0, 0.0, 0.65)
	visual_rotation = physics_visual_rotation

	var h_norm: float = clampf(height / 190.0, 0.0, 1.0)
	shadow_rx = lerpf(9.5, 4.8, h_norm)
	shadow_ry = lerpf(5.0, 2.5, h_norm)
	shadow_alpha = lerpf(0.46, 0.18, h_norm)
	shadow_offset = Vector2(lerpf(0.0, 4.0, h_norm), lerpf(6.0, 9.5, h_norm))

	# Subtle trail for fast kicks, power shots, finesse curl, or lofted arcs
	var trail_threshold: float = 240.0 if last_kick_was_shot else 300.0
	if spd > trail_threshold or is_airborne or absf(spin.y) > 0.35:
		trail_points.push_front(ball_pos)
		trail_heights.push_front(height)
		if trail_points.size() > MAX_TRAIL_POINTS:
			trail_points.pop_back()
			trail_heights.pop_back()
	elif not trail_points.is_empty():
		trail_points.pop_back()
		trail_heights.pop_back()

	# Advance impact bursts without per-frame reallocations
	var idx: int = bursts.size() - 1
	while idx >= 0:
		var b: Dictionary = bursts[idx]
		var rem: float = float(b["timer"]) - dt
		if rem <= 0.0:
			bursts.remove_at(idx)
		else:
			b["timer"] = rem
		idx -= 1


func trigger_kick_impact(world_pos: Vector2, kick_type: int, is_shot: bool, spin_y: float = 0.0) -> void:
	var col: Color = Color(0.78, 0.96, 1.0, 0.90)
	var max_r: float = 20.0
	var dur: float = 0.22
	if is_shot:
		if kick_type == BallTrajectory.KickType.POWER_SHOT:
			col = Color(1.0, 0.86, 0.26, 0.96)
			max_r = 32.0
			dur = 0.28
		elif kick_type == BallTrajectory.KickType.FINESSE_SHOT or absf(spin_y) > 0.35:
			col = Color(1.0, 0.56, 0.30, 0.94)
			max_r = 28.0
			dur = 0.26
		else:
			col = Color(1.0, 0.92, 0.45, 0.92)
			max_r = 26.0
			dur = 0.24
	elif kick_type == BallTrajectory.KickType.LOFTED_PASS:
		col = Color(0.95, 0.98, 1.0, 0.90)
		max_r = 24.0
		dur = 0.24
	_push_burst("kick_impact", world_pos, col, 8.0, max_r, dur, 6 if is_shot else 4)


func trigger_bounce_impact(world_pos: Vector2, impact_vz: float) -> void:
	var strength: float = clampf(impact_vz / 280.0, 0.35, 1.0)
	_push_burst("bounce", world_pos, Color(0.86, 0.95, 0.84, 0.65 * strength), 6.0, 14.0 + 10.0 * strength, 0.20, 0)


func trigger_post_hit(world_pos: Vector2) -> void:
	_push_burst("post_hit", world_pos, Color(1.0, 0.94, 0.56, 0.98), 8.0, 36.0, 0.36, 8)


func trigger_goal_impact(world_pos: Vector2, scored_by_home: bool) -> void:
	var col: Color = Color(1.0, 0.84, 0.22, 0.98) if scored_by_home else Color(0.45, 0.78, 1.0, 0.98)
	_push_burst("goal_impact", world_pos, col, 10.0, 52.0, 0.52, 12)


func _push_burst(
	kind: String,
	world_pos: Vector2,
	col: Color,
	min_r: float,
	max_r: float,
	dur: float,
	sparks: int
) -> void:
	if bursts.size() >= MAX_BURSTS:
		bursts.pop_front()
	bursts.append({
		"kind": kind,
		"pos": world_pos,
		"color": col,
		"min_r": min_r,
		"max_r": max_r,
		"timer": dur,
		"duration": dur,
		"sparks": sparks
	})
	last_fx_event = kind
	total_fx_triggered += 1


func draw_on(canvas: CanvasItem, ball_pos: Vector2, height: float, spin: Vector3, last_kick_was_shot: bool) -> void:
	if canvas == null:
		return

	# 1. Subtle readable motion trail for fast kicks / power shots / curling finesse
	if trail_points.size() >= 2:
		var is_finesse: bool = absf(spin.y) > 0.35
		var base_col: Color = Color(0.99, 0.86, 0.30, 0.54) if last_kick_was_shot else Color(0.76, 0.94, 1.0, 0.42)
		if is_finesse:
			base_col = Color(1.0, 0.55, 0.32, 0.60)
		for i in range(trail_points.size()):
			var t: float = 1.0 - (float(i) / float(trail_points.size()))
			var local_pt: Vector2 = (trail_points[i] - ball_pos) + Vector2(0.0, -trail_heights[i] * 0.58)
			canvas.draw_circle(local_pt, 2.0 + t * (4.2 if last_kick_was_shot else 3.4), Color(base_col.r, base_col.g, base_col.b, base_col.a * t))

	# 2. Ground contact shadow ellipse (shrinks & shifts smoothly with altitude)
	_draw_ellipse(canvas, shadow_offset, shadow_rx, shadow_ry, Color(0.04, 0.09, 0.06, shadow_alpha))

	# 3. Crisp white halo when lofted high
	if height > 18.0:
		var alt_pos := Vector2(0.0, visual_altitude_offset)
		var ring_r: float = 10.5 * visual_scale
		canvas.draw_arc(alt_pos, ring_r, 0.0, TAU, 18, Color(1.0, 1.0, 1.0, 0.48), 1.6)

	# 4. Kick / Bounce / Post / Goal impact FX bursts
	for b in bursts:
		var dur: float = maxf(0.01, float(b["duration"]))
		var prog: float = 1.0 - clampf(float(b["timer"]) / dur, 0.0, 1.0)
		var alpha: float = (1.0 - prog)
		var base_c: Color = b["color"] as Color
		var draw_c: Color = Color(base_c.r, base_c.g, base_c.b, base_c.a * alpha)
		var local_origin: Vector2 = (b["pos"] as Vector2) - ball_pos
		var radius: float = lerpf(float(b["min_r"]), float(b["max_r"]), prog)
		canvas.draw_arc(local_origin, radius, 0.0, TAU, 18, draw_c, 2.4 if prog < 0.5 else 1.5)
		var sparks: int = int(b["sparks"])
		if sparks > 0:
			for s in range(sparks):
				var ang: float = (float(s) / float(sparks)) * TAU + prog * 0.6
				var dir: Vector2 = Vector2(cos(ang), sin(ang))
				canvas.draw_line(local_origin + dir * (radius * 0.62), local_origin + dir * (radius * 1.18), draw_c, 2.0)


func _draw_ellipse(canvas: CanvasItem, center: Vector2, rx: float, ry: float, col: Color) -> void:
	if _unit_ellipse_x.size() != ELLIPSE_SEGS:
		_unit_ellipse_x.resize(ELLIPSE_SEGS)
		_unit_ellipse_y.resize(ELLIPSE_SEGS)
		for k in range(ELLIPSE_SEGS):
			var a: float = (float(k) / float(ELLIPSE_SEGS)) * TAU
			_unit_ellipse_x[k] = cos(a)
			_unit_ellipse_y[k] = sin(a)
	if _shadow_pts.size() != ELLIPSE_SEGS:
		_shadow_pts.resize(ELLIPSE_SEGS)
	for i in range(ELLIPSE_SEGS):
		_shadow_pts[i] = Vector2(center.x + _unit_ellipse_x[i] * rx, center.y + _unit_ellipse_y[i] * ry)
	canvas.draw_colored_polygon(_shadow_pts, col)
