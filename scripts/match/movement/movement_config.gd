class_name MovementConfig
extends Resource

## Centralized tunable locomotion parameters for BEYOND THE PITCH Phase 3.
## Shared by both user-controlled and AI-controlled footballers across all 22 players.

# --- Speed Tiers (world units/sec on 2200x1360 pitch) ---
@export var walk_speed_factor: float = 0.44
@export var jog_speed_factor: float = 0.74
@export var base_run_speed: float = 132.0
@export var pace_speed_scale: float = 1.15
@export var sprint_multiplier: float = 1.34
@export var gk_speed_multiplier: float = 0.92
@export var max_speed_cap: float = 360.0

# --- Input Magnitude Thresholds ---
@export var input_deadzone: float = 0.06
@export var walk_input_threshold: float = 0.45
@export var jog_input_threshold: float = 0.82

# --- Acceleration Curves (world units/sec^2) ---
@export var accel_from_standing: float = 890.0
@export var accel_jogging: float = 640.0
@export var accel_sprinting: float = 540.0
@export var accel_speed_falloff: float = 0.44
@export var pace_accel_bonus_scale: float = 0.34

# --- Deceleration & Active Braking (world units/sec^2) ---
@export var natural_deceleration: float = 480.0
@export var active_braking_deceleration: float = 1040.0
@export var braking_dot_threshold: float = -0.35
@export var braking_min_speed: float = 95.0
@export var stop_speed_threshold: float = 5.0

# --- Turning, Agility & Momentum ---
@export var base_turn_rate_rad: float = 11.8
@export var sprint_turn_rate_rad: float = 5.4
@export var agility_turn_scale: float = 0.46
@export var sharp_turn_angle_rad: float = 1.15
@export var sharp_turn_min_speed: float = 110.0
@export var sharp_turn_momentum_loss: float = 0.28
@export var strength_balance_mitigation: float = 0.36
@export var lateral_grip_rate: float = 7.2

# --- Ball Carrying & Shielding ---
@export var dribble_base_speed_factor: float = 0.83
@export var dribble_attr_speed_bonus: float = 0.0014
@export var sprint_dribble_turn_penalty: float = 0.80
@export var shielding_speed_factor: float = 0.50
@export var shielding_turn_factor: float = 0.78
@export var shielding_strength_bonus: float = 0.14
@export var sharp_turn_ball_stress_scale: float = 1.0

# --- Stamina & Fatigue ---
@export var max_stamina: float = 100.0
@export var sprint_stamina_drain_base: float = 22.5
@export var sprint_stamina_drain_min: float = 9.5
@export var shield_stamina_drain: float = 4.2
@export var moving_recovery_rate: float = 6.5
@export var stationary_recovery_rate: float = 16.0
@export var stamina_attr_drain_reduction: float = 0.12
@export var stamina_attr_recovery_bonus: float = 0.08
@export var recovery_delay_after_sprint: float = 0.36
@export var sprint_enter_min_stamina: float = 12.0
@export var exhausted_recover_stamina: float = 20.0
@export var sprint_exit_min_stamina: float = 4.0
@export var low_stamina_threshold: float = 28.0
@export var low_stamina_min_speed_factor: float = 0.78
@export var low_stamina_accel_factor: float = 0.82
@export var fatigue_accumulation_rate: float = 0.020
@export var fatigue_recovery_rate: float = 0.014
@export var max_fatigue_speed_penalty: float = 0.10

# --- Numerical Stability ---
@export var max_delta_step: float = 0.05
