class_name MatchCamera
extends Camera2D

## Broadcast 2D camera for the 2200x1360 11v11 pitch.
## Supports Standard (close action) and Wide (tactical overview) zoom modes,
## smart user+ball tracking, smooth interpolation, and strict world-bound clamping.

enum CameraMode {
	STANDARD,
	WIDE
}

signal mode_changed(new_mode: int)

@export var standard_zoom: float = 0.92
@export var wide_zoom: float = 0.52
@export var follow_smoothing: float = 6.5
@export var zoom_smoothing: float = 6.0
@export var look_ahead_factor: float = 0.14

var mode: CameraMode = CameraMode.STANDARD
var _target_player: Node2D = null
var _target_ball: Node2D = null
var _desired_zoom_scalar: float = 0.92


func _ready() -> void:
	enabled = true
	position_smoothing_enabled = false
	_desired_zoom_scalar = standard_zoom
	zoom = Vector2(_desired_zoom_scalar, _desired_zoom_scalar)
	global_position = clamp_camera_position(PitchGeometry.CENTER_SPOT, _desired_zoom_scalar)


func set_targets(player: Node2D, ball: Node2D) -> void:
	_target_player = player
	_target_ball = ball


func set_mode(new_mode: CameraMode, instant: bool = false) -> void:
	mode = new_mode
	_desired_zoom_scalar = wide_zoom if mode == CameraMode.WIDE else standard_zoom
	if instant:
		zoom = Vector2(_desired_zoom_scalar, _desired_zoom_scalar)
		global_position = clamp_camera_position(_compute_raw_focus_point(), _desired_zoom_scalar)
	mode_changed.emit(int(mode))


func toggle_mode() -> CameraMode:
	var next_mode: CameraMode = CameraMode.WIDE if mode == CameraMode.STANDARD else CameraMode.STANDARD
	set_mode(next_mode, false)
	return next_mode


func get_mode_label() -> String:
	return "WIDE" if mode == CameraMode.WIDE else "STD"


func snap_to_focus() -> void:
	zoom = Vector2(_desired_zoom_scalar, _desired_zoom_scalar)
	global_position = clamp_camera_position(_compute_raw_focus_point(), _desired_zoom_scalar)


func _process(delta: float) -> void:
	var target_zoom_vec := Vector2(_desired_zoom_scalar, _desired_zoom_scalar)
	zoom = zoom.lerp(target_zoom_vec, minf(1.0, delta * zoom_smoothing))

	var raw_focus: Vector2 = _compute_raw_focus_point()
	var clamped_focus: Vector2 = clamp_camera_position(raw_focus, zoom.x)
	global_position = global_position.lerp(clamped_focus, minf(1.0, delta * follow_smoothing))
	# Enforce hard clamp after lerp so camera never drifts outside world boundaries
	global_position = clamp_camera_position(global_position, zoom.x)


func _compute_raw_focus_point() -> Vector2:
	var has_player: bool = _target_player != null and is_instance_valid(_target_player)
	var has_ball: bool = _target_ball != null and is_instance_valid(_target_ball)

	if mode == CameraMode.WIDE:
		# Wide tactical mode anchors gently near center + ball bias
		if has_ball:
			return PitchGeometry.CENTER_SPOT.lerp(_target_ball.global_position, 0.35)
		return PitchGeometry.CENTER_SPOT

	if has_player and has_ball:
		var p_pos: Vector2 = _target_player.global_position
		var b_pos: Vector2 = _target_ball.global_position
		var dist: float = p_pos.distance_to(b_pos)
		# Follow player+ball blend closely when near action, lean slightly toward ball when far
		var ball_weight: float = clampf(0.38 + (dist / 1200.0) * 0.27, 0.38, 0.65)
		var base_focus: Vector2 = p_pos.lerp(b_pos, ball_weight)
		var ball_vel: Variant = _target_ball.get("velocity")
		if ball_vel is Vector2:
			base_focus += (ball_vel as Vector2).limit_length(350.0) * look_ahead_factor
		return base_focus

	if has_ball:
		return _target_ball.global_position
	if has_player:
		return _target_player.global_position
	return PitchGeometry.CENTER_SPOT


func get_effective_viewport_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp != null:
		var sz: Vector2 = vp.get_visible_rect().size
		if sz.x > 10.0 and sz.y > 10.0:
			return sz
	return Vector2(1280.0, 720.0)


func clamp_camera_position(desired_pos: Vector2, zoom_scalar: float) -> Vector2:
	var z: float = maxf(0.25, zoom_scalar)
	var vp_size: Vector2 = get_effective_viewport_size()
	var half_view: Vector2 = (vp_size / z) * 0.5
	var bounds: Rect2 = PitchGeometry.WORLD_RECT

	var min_x: float = bounds.position.x + half_view.x
	var max_x: float = bounds.end.x - half_view.x
	var min_y: float = bounds.position.y + half_view.y
	var max_y: float = bounds.end.y - half_view.y

	var cx: float = bounds.get_center().x if min_x >= max_x else clampf(desired_pos.x, min_x, max_x)
	var cy: float = bounds.get_center().y if min_y >= max_y else clampf(desired_pos.y, min_y, max_y)
	return Vector2(cx, cy)


func get_visible_world_rect() -> Rect2:
	var z: float = maxf(0.25, zoom.x)
	var size_world: Vector2 = get_effective_viewport_size() / z
	return Rect2(global_position - size_world * 0.5, size_world)


func is_within_world_bounds(tolerance: float = 2.0) -> bool:
	var vis: Rect2 = get_visible_world_rect()
	var wr: Rect2 = PitchGeometry.WORLD_RECT.grow(tolerance)
	return (
		vis.position.x >= wr.position.x
		and vis.position.y >= wr.position.y
		and vis.end.x <= wr.end.x
		and vis.end.y <= wr.end.y
	)
