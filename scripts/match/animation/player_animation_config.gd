class_name PlayerAnimationConfig
extends Resource

## Tunable configuration for Phase 9 16-Bit Player & Goalkeeper Animations.
## Pure data resource; zero gameplay authority.

@export var idle_fps: float = 2.4
@export var walk_base_fps: float = 5.5
@export var jog_base_fps: float = 8.0
@export var run_base_fps: float = 10.5
@export var sprint_base_fps: float = 14.5
@export var shield_fps: float = 4.5
@export var dribble_fps: float = 9.0
@export var celebration_fps: float = 7.5
@export var gk_ready_fps: float = 3.2
@export var gk_lateral_fps: float = 8.5

# Action pose durations (strictly visual follow-through synchronized to gameplay execution)
@export var pass_anim_duration: float = 0.24
@export var lofted_pass_anim_duration: float = 0.30
@export var shot_anim_duration: float = 0.32
@export var power_shot_anim_duration: float = 0.36
@export var standing_tackle_anim_duration: float = 0.26
@export var sliding_tackle_anim_duration: float = 0.34
@export var intercept_anim_duration: float = 0.28
@export var header_anim_duration: float = 0.32
@export var gk_catch_anim_duration: float = 0.34
@export var gk_parry_anim_duration: float = 0.34
@export var gk_distribute_anim_duration: float = 0.30

# Locomotion acceleration/deceleration detection & anti-jitter dwell
@export var accel_threshold_per_sec: float = 140.0
@export var decel_threshold_per_sec: float = -160.0
@export var min_locomotion_dwell: float = 0.04
@export var min_speed_scale: float = 0.55
@export var max_speed_scale: float = 1.65
