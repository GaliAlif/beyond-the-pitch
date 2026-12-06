class_name RefereeAnimationController
extends Node2D

## Phase 9 Expressive 16-Bit On-Pitch Referee Visual Entity.
## Strictly non-colliding presentation layer synchronized to Phase 7 RefereeSystem
## and match lifecycle events (whistle, foul signal, advantage, yellow card,
## red card, goal, kickoff, half-time, full-time).
## NEVER modifies referee rulings, ball physics, or player collisions.

enum RefAnimState {
	IDLE,
	JOG,
	WHISTLE,
	FOUL_SIGNAL,
	ADVANTAGE_SIGNAL,
	YELLOW_CARD,
	RED_CARD,
	MATCH_SIGNAL
}

const SHEET_HFRAMES: int = 8
const SHEET_VFRAMES: int = 1

var current_state: int = RefAnimState.IDLE
var signal_timer: float = 0.0
var signal_duration: float = 0.0
var signal_label: String = ""
var signal_dir: Vector2 = Vector2.RIGHT
var last_signal_event: String = ""

var _sprite: Sprite2D = null
var _label: Label = null
var _jog_phase: float = 0.0
var _velocity: Vector2 = Vector2.ZERO
var _vis_state: int = -1
var _vis_frame: int = -1
var _vis_flip: bool = false
var _vis_label: String = "__init__"
var _vis_label_state: int = -1
var _vis_signal_dir: Vector2 = Vector2.ZERO


func _ready() -> void:
	z_index = 6
	_sprite = Sprite2D.new()
	_sprite.name = "RefereeSprite"
	var tex: Texture2D = PlayerSpriteAnimator.get_shared_sheet("referee")
	if tex != null:
		_sprite.texture = tex
		_sprite.hframes = SHEET_HFRAMES if tex.get_width() >= 256 else 1
		_sprite.vframes = SHEET_VFRAMES
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)

	_label = Label.new()
	_label.name = "SignalLabel"
	_label.position = Vector2(-56.0, -34.0)
	_label.size = Vector2(112.0, 16.0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 10)
	_label.visible = false
	add_child(_label)
	global_position = PitchGeometry.CENTER_SPOT + Vector2(0.0, -155.0)


func reset_to_center() -> void:
	current_state = RefAnimState.IDLE
	signal_timer = 0.0
	signal_duration = 0.0
	signal_label = ""
	_velocity = Vector2.ZERO
	global_position = PitchGeometry.CENTER_SPOT + Vector2(0.0, -155.0)
	_sync_visuals()


func trigger_whistle(label_text: String = "WHISTLE", duration: float = 1.1) -> void:
	_set_signal(RefAnimState.WHISTLE, label_text, duration, "whistle")


func trigger_foul_signal(awarded_team_id: int, duration: float = 1.4) -> void:
	signal_dir = Vector2(1.0 if awarded_team_id == 0 else -1.0, 0.0)
	_set_signal(RefAnimState.FOUL_SIGNAL, "FOUL", duration, "foul_signal")


func trigger_advantage(awarded_team_id: int, duration: float = 1.4) -> void:
	signal_dir = Vector2(1.0 if awarded_team_id == 0 else -1.0, 0.0)
	_set_signal(RefAnimState.ADVANTAGE_SIGNAL, "ADVANTAGE", duration, "advantage_signal")


func trigger_yellow_card(player_name: String = "", duration: float = 1.8) -> void:
	var txt: String = "YELLOW CARD" if player_name.is_empty() else "YC: %s" % player_name.split(" ")[0]
	_set_signal(RefAnimState.YELLOW_CARD, txt, duration, "yellow_card")


func trigger_red_card(player_name: String = "", duration: float = 2.0) -> void:
	var txt: String = "RED CARD!" if player_name.is_empty() else "RC: %s" % player_name.split(" ")[0]
	_set_signal(RefAnimState.RED_CARD, txt, duration, "red_card")


func trigger_match_signal(event_tag: String, duration: float = 1.5) -> void:
	_set_signal(RefAnimState.MATCH_SIGNAL, event_tag, duration, event_tag.to_lower())


func _set_signal(state_id: int, text: String, duration: float, event_key: String) -> void:
	current_state = state_id
	signal_duration = maxf(0.2, duration)
	signal_timer = signal_duration
	signal_label = text
	last_signal_event = event_key
	_sync_visuals()


func step_visual(delta: float, ball_pos: Vector2, focus_pos: Vector2, is_advantage_active: bool) -> void:
	var dt: float = clampf(delta, 0.0, 0.1) if (not is_nan(delta) and not is_inf(delta)) else 0.0

	if signal_timer > 0.0:
		signal_timer = maxf(0.0, signal_timer - dt)
		if signal_timer <= 0.0:
			current_state = RefAnimState.IDLE
			signal_label = ""

	# Keep advantage gesture visible while RefereeSystem.advantage_active is true
	if is_advantage_active and signal_timer <= 0.0:
		current_state = RefAnimState.ADVANTAGE_SIGNAL
		signal_label = "ADVANTAGE"

	# Track parallel to play at a respectful non-interfering offset
	var desired_y: float = ball_pos.y - 145.0 if ball_pos.y > PitchGeometry.CENTER_SPOT.y - 120.0 else ball_pos.y + 145.0
	var target: Vector2 = PitchGeometry.clamp_to_pitch(Vector2(lerpf(ball_pos.x, focus_pos.x, 0.35), desired_y), 48.0)
	var diff: Vector2 = target - global_position
	var dist: float = diff.length()
	if signal_timer <= 0.0 and dist > 26.0:
		var spd: float = minf(175.0, dist * 2.2)
		_velocity = (diff / dist) * spd
		global_position += _velocity * dt
		if current_state != RefAnimState.ADVANTAGE_SIGNAL:
			current_state = RefAnimState.JOG
		_jog_phase += dt * 7.5
	else:
		_velocity = _velocity.move_toward(Vector2.ZERO, 420.0 * dt)
		if signal_timer <= 0.0 and current_state == RefAnimState.JOG:
			current_state = RefAnimState.IDLE

	_sync_visuals()


func _sync_visuals() -> void:
	var needs_redraw: bool = (current_state != _vis_state)
	if current_state == RefAnimState.WHISTLE and signal_timer > 0.0:
		needs_redraw = true
	elif current_state == RefAnimState.FOUL_SIGNAL and signal_dir != _vis_signal_dir:
		_vis_signal_dir = signal_dir
		needs_redraw = true

	if _sprite != null:
		var frame_idx: int = 0
		var next_flip: bool = _sprite.flip_h
		match current_state:
			RefAnimState.IDLE:
				frame_idx = 0
			RefAnimState.JOG:
				frame_idx = 1 if int(floor(_jog_phase)) % 2 == 0 else 0
				if absf(_velocity.x) > 12.0:
					next_flip = _velocity.x < 0.0
			RefAnimState.WHISTLE:
				frame_idx = 2
			RefAnimState.FOUL_SIGNAL:
				frame_idx = 3
				next_flip = signal_dir.x < 0.0
			RefAnimState.ADVANTAGE_SIGNAL:
				frame_idx = 4
			RefAnimState.YELLOW_CARD:
				frame_idx = 5
				next_flip = false
			RefAnimState.RED_CARD:
				frame_idx = 6
				next_flip = false
			RefAnimState.MATCH_SIGNAL:
				frame_idx = 7
		var clamped_f: int = clampi(frame_idx, 0, maxi(0, _sprite.hframes - 1))
		if clamped_f != _vis_frame:
			_vis_frame = clamped_f
			_sprite.frame = clamped_f
		if next_flip != _vis_flip:
			_vis_flip = next_flip
			_sprite.flip_h = next_flip
		var bob_y: float = -absf(sin(_jog_phase)) * 1.6 if current_state == RefAnimState.JOG else 0.0
		if absf(_sprite.position.y - bob_y) > 0.05:
			_sprite.position = Vector2(0.0, bob_y)

	if _label != null:
		if signal_label != _vis_label:
			_vis_label = signal_label
			_label.visible = not signal_label.is_empty()
			_label.text = signal_label
		if current_state != _vis_label_state:
			_vis_label_state = current_state
			var col: Color = Color(0.95, 0.98, 1.0)
			if current_state == RefAnimState.YELLOW_CARD:
				col = Color(1.0, 0.90, 0.20)
			elif current_state == RefAnimState.RED_CARD:
				col = Color(1.0, 0.34, 0.32)
			elif current_state == RefAnimState.ADVANTAGE_SIGNAL:
				col = Color(0.36, 0.96, 0.58)
			elif current_state == RefAnimState.WHISTLE or current_state == RefAnimState.FOUL_SIGNAL:
				col = Color(0.98, 0.84, 0.32)
			_label.add_theme_color_override("font_color", col)

	_vis_state = current_state
	if needs_redraw:
		queue_redraw()


func _draw() -> void:
	# Subtle referee indicator ring under feet
	draw_arc(Vector2(0.0, 10.0), 13.0, 0.0, TAU, 16, Color(0.86, 0.90, 0.96, 0.42), 1.4)

	if current_state == RefAnimState.WHISTLE and signal_timer > 0.0:
		var p: float = 1.0 - clampf(signal_timer / maxf(0.1, signal_duration), 0.0, 1.0)
		draw_arc(Vector2(4.0, -4.0), 8.0 + p * 18.0, -0.8, 0.8, 10, Color(1.0, 0.96, 0.65, 1.0 - p), 2.0)
	elif current_state == RefAnimState.YELLOW_CARD:
		draw_rect(Rect2(10.0, -24.0, 10.0, 14.0), Color(1.0, 0.88, 0.14, 0.98), true)
		draw_rect(Rect2(10.0, -24.0, 10.0, 14.0), Color(0.12, 0.10, 0.04, 0.95), false, 1.4)
	elif current_state == RefAnimState.RED_CARD:
		draw_rect(Rect2(10.0, -24.0, 10.0, 14.0), Color(0.96, 0.18, 0.18, 0.98), true)
		draw_rect(Rect2(10.0, -24.0, 10.0, 14.0), Color(0.12, 0.04, 0.04, 0.95), false, 1.4)
	elif current_state == RefAnimState.ADVANTAGE_SIGNAL:
		draw_arc(Vector2(0.0, 10.0), 18.0, 0.0, TAU, 18, Color(0.32, 0.95, 0.56, 0.82), 2.0)
	elif current_state == RefAnimState.FOUL_SIGNAL:
		var d: Vector2 = signal_dir.normalized() if signal_dir.length_squared() > 0.01 else Vector2.RIGHT
		draw_line(d * 14.0, d * 34.0, Color(1.0, 0.86, 0.28, 0.92), 2.4)
