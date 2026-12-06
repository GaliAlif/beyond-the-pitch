class_name PitchGeometry
extends RefCounted

## Single source of truth for world-space 11v11 football pitch dimensions,
## markings, goal geometry, and normalized <-> world coordinate conversions.
##
## Playable Pitch: 2200 x 1360 world units (aspect ratio ~1.618).
## World Bounds (including stadium apron/nets): 2480 x 1600 world units.

const PITCH_WIDTH: float = 2200.0
const PITCH_HEIGHT: float = 1360.0
const MARGIN_X: float = 140.0
const MARGIN_Y: float = 120.0

const WORLD_RECT: Rect2 = Rect2(
	0.0,
	0.0,
	PITCH_WIDTH + MARGIN_X * 2.0,
	PITCH_HEIGHT + MARGIN_Y * 2.0
)

const PITCH_RECT: Rect2 = Rect2(MARGIN_X, MARGIN_Y, PITCH_WIDTH, PITCH_HEIGHT)
const CENTER_SPOT: Vector2 = Vector2(MARGIN_X + PITCH_WIDTH * 0.5, MARGIN_Y + PITCH_HEIGHT * 0.5)
const CENTER_CIRCLE_RADIUS: float = 165.0

# Penalty areas (~16.5m x 40.3m proportion)
const PENALTY_AREA_WIDTH: float = 340.0
const PENALTY_AREA_HEIGHT: float = 720.0
const LEFT_PENALTY_RECT: Rect2 = Rect2(
	MARGIN_X,
	CENTER_SPOT.y - PENALTY_AREA_HEIGHT * 0.5,
	PENALTY_AREA_WIDTH,
	PENALTY_AREA_HEIGHT
)
const RIGHT_PENALTY_RECT: Rect2 = Rect2(
	MARGIN_X + PITCH_WIDTH - PENALTY_AREA_WIDTH,
	CENTER_SPOT.y - PENALTY_AREA_HEIGHT * 0.5,
	PENALTY_AREA_WIDTH,
	PENALTY_AREA_HEIGHT
)

# Goal areas / six-yard boxes (~5.5m x 18.3m proportion)
const GOAL_AREA_WIDTH: float = 116.0
const GOAL_AREA_HEIGHT: float = 340.0
const LEFT_GOAL_AREA_RECT: Rect2 = Rect2(
	MARGIN_X,
	CENTER_SPOT.y - GOAL_AREA_HEIGHT * 0.5,
	GOAL_AREA_WIDTH,
	GOAL_AREA_HEIGHT
)
const RIGHT_GOAL_AREA_RECT: Rect2 = Rect2(
	MARGIN_X + PITCH_WIDTH - GOAL_AREA_WIDTH,
	CENTER_SPOT.y - GOAL_AREA_HEIGHT * 0.5,
	GOAL_AREA_WIDTH,
	GOAL_AREA_HEIGHT
)

# Penalty spots (~11m proportion)
const PENALTY_SPOT_OFFSET: float = 220.0
const LEFT_PENALTY_SPOT: Vector2 = Vector2(MARGIN_X + PENALTY_SPOT_OFFSET, CENTER_SPOT.y)
const RIGHT_PENALTY_SPOT: Vector2 = Vector2(MARGIN_X + PITCH_WIDTH - PENALTY_SPOT_OFFSET, CENTER_SPOT.y)

# Goals (slightly generous width for responsive top-down playability)
const GOAL_WIDTH: float = 176.0
const GOAL_DEPTH: float = 52.0
const GOAL_Y_MIN: float = CENTER_SPOT.y - GOAL_WIDTH * 0.5
const GOAL_Y_MAX: float = CENTER_SPOT.y + GOAL_WIDTH * 0.5
const LEFT_GOAL_CENTER: Vector2 = Vector2(MARGIN_X, CENTER_SPOT.y)
const RIGHT_GOAL_CENTER: Vector2 = Vector2(MARGIN_X + PITCH_WIDTH, CENTER_SPOT.y)
const LEFT_GOAL_NET_RECT: Rect2 = Rect2(MARGIN_X - GOAL_DEPTH, GOAL_Y_MIN, GOAL_DEPTH, GOAL_WIDTH)
const RIGHT_GOAL_NET_RECT: Rect2 = Rect2(MARGIN_X + PITCH_WIDTH, GOAL_Y_MIN, GOAL_DEPTH, GOAL_WIDTH)

# Corners
const CORNER_ARC_RADIUS: float = 24.0
const CORNER_TOP_LEFT: Vector2 = Vector2(MARGIN_X, MARGIN_Y)
const CORNER_TOP_RIGHT: Vector2 = Vector2(MARGIN_X + PITCH_WIDTH, MARGIN_Y)
const CORNER_BOTTOM_LEFT: Vector2 = Vector2(MARGIN_X, MARGIN_Y + PITCH_HEIGHT)
const CORNER_BOTTOM_RIGHT: Vector2 = Vector2(MARGIN_X + PITCH_WIDTH, MARGIN_Y + PITCH_HEIGHT)


static func get_aspect_ratio() -> float:
	return PITCH_WIDTH / PITCH_HEIGHT


## Maps normalized formation/tactical coordinates [0..1, 0..1] to world coordinates.
## norm.x = 0.0 is own goal line, 0.5 is halfway line, 1.0 is opponent goal line.
## norm.y = 0.0 is team's left flank (top when attacking right), 1.0 is team's right flank.
## When attack_dir == -1 (attacking left), both X and Y mirror cleanly around center.
static func normalized_to_world(norm_pos: Vector2, attack_dir: int = 1) -> Vector2:
	var nx: float = clampf(norm_pos.x, 0.0, 1.0)
	var ny: float = clampf(norm_pos.y, 0.0, 1.0)
	if attack_dir < 0:
		return Vector2(
			PITCH_RECT.end.x - nx * PITCH_WIDTH,
			PITCH_RECT.end.y - ny * PITCH_HEIGHT
		)
	return Vector2(
		PITCH_RECT.position.x + nx * PITCH_WIDTH,
		PITCH_RECT.position.y + ny * PITCH_HEIGHT
	)


## Maps any world coordinate into pitch-relative normalized coordinates [0..1, 0..1]
## (left-to-right, top-to-bottom), useful for minimap and spatial queries.
static func world_to_normalized(world_pos: Vector2) -> Vector2:
	return Vector2(
		clampf((world_pos.x - PITCH_RECT.position.x) / PITCH_WIDTH, 0.0, 1.0),
		clampf((world_pos.y - PITCH_RECT.position.y) / PITCH_HEIGHT, 0.0, 1.0)
	)


static func clamp_to_pitch(world_pos: Vector2, margin: float = 12.0) -> Vector2:
	return Vector2(
		clampf(world_pos.x, PITCH_RECT.position.x + margin, PITCH_RECT.end.x - margin),
		clampf(world_pos.y, PITCH_RECT.position.y + margin, PITCH_RECT.end.y - margin)
	)


static func is_within_pitch(world_pos: Vector2, margin: float = 0.0) -> bool:
	return (
		world_pos.x >= PITCH_RECT.position.x - margin
		and world_pos.x <= PITCH_RECT.end.x + margin
		and world_pos.y >= PITCH_RECT.position.y - margin
		and world_pos.y <= PITCH_RECT.end.y + margin
	)


static func is_in_goal_mouth_y(y: float) -> bool:
	return y >= GOAL_Y_MIN and y <= GOAL_Y_MAX


static func get_attack_goal_center(attack_dir: int) -> Vector2:
	return RIGHT_GOAL_CENTER if attack_dir >= 0 else LEFT_GOAL_CENTER


static func get_own_goal_center(attack_dir: int) -> Vector2:
	return LEFT_GOAL_CENTER if attack_dir >= 0 else RIGHT_GOAL_CENTER


static func get_corners() -> Array[Vector2]:
	return [CORNER_TOP_LEFT, CORNER_TOP_RIGHT, CORNER_BOTTOM_LEFT, CORNER_BOTTOM_RIGHT]
