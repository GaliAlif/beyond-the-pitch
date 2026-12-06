class_name GoalkeeperAIConfig
extends Resource

## Centralized tunable parameters for Phase 6 Specialized Goalkeeper AI.
## Keeps goal positioning, shot prediction, reaction delay, diving kinematics,
## catch-vs-parry thresholds, rebound recovery, and distribution cleanly configurable.

# Decision cadence (independent from outfield 5 Hz / 10 Hz AI)
@export var decision_interval: float = 0.05          # 20 Hz goalkeeper decision update
@export var prediction_max_horizon: float = 1.65     # Seconds ahead to predict incoming trajectories
@export var prediction_step_dt: float = 0.04         # Physics sub-step reused via BallTrajectory

# A. Goal Positioning & Angle Bisection
@export var min_line_depth: float = 24.0             # Minimum stand-off from own goal line
@export var max_line_depth: float = 128.0            # Max normal angle-narrowing stand-off
@export var sweeper_max_depth: float = 215.0         # Max stand-off when ball is deep in opponent half
@export var penalty_area_margin: float = 18.0        # Stay cleanly inside penalty area bounds
@export var goal_post_clamp_margin: float = 12.0     # Margin inside posts for baseline positioning
@export var angle_bisection_weight: float = 0.82     # Blend between pure angle bisection and lateral clamp
@export var positioning_deadzone: float = 6.5        # Anti-oscillation deadzone around anchor
@export var positioning_smoothing: float = 0.35      # Anchor low-pass smoothing factor per decision tick

# B. Shot Threat Detection
@export var threat_min_ball_speed: float = 190.0     # Min incoming speed toward goal to evaluate shot threat
@export var dangerous_shot_speed: float = 340.0      # Speed considered an active shot rather than slow roll
@export var high_shot_height_threshold: float = 30.0 # Height separating low vs high dives / aerial catches
@export var aerial_catch_max_speed: float = 490.0    # Max speed for clean overhead aerial catch
@export var aerial_catch_min_height: float = 24.0    # Min altitude to classify save as AERIAL_CATCH

# C. Reaction System (bounded attribute scaling)
@export var reaction_delay_min: float = 0.045        # Elite GK reaction delay (seconds)
@export var reaction_delay_max: float = 0.210        # Low-rated GK reaction delay (seconds)
@export var anticipation_positioning_weight: float = 0.28
@export var anticipation_decisions_weight: float = 0.22
@export var anticipation_reflexes_weight: float = 0.50

# D. Diving System
@export var standing_save_radius: float = 34.0       # Lateral offset handled by standing save without diving
@export var base_dive_reach: float = 88.0            # Base lateral dive reach (scaled by agility & reflexes)
@export var elite_dive_reach_bonus: float = 38.0     # Additional reach for top agility/reflexes
@export var base_dive_speed: float = 335.0           # Horizontal dive burst speed
@export var elite_dive_speed_bonus: float = 105.0    # Agility-scaled dive burst bonus
@export var dive_duration: float = 0.34              # Committed dive duration (cannot reverse direction)
@export var dive_recovery_min: float = 0.30          # Elite agility recovery delay after dive
@export var dive_recovery_max: float = 0.58          # Low agility recovery delay after dive
@export var dive_contact_reach_bonus: float = 10.0   # Extra physical arm extension during active dive
@export var high_dive_height_bonus: float = 16.0     # Extra vertical reach during DIVE_HIGH / AERIAL_CATCH
@export var dive_trigger_max_time: float = 0.52      # Max time-to-plane before committing to dive

# E. Catch vs Parry & Safe-Zone Parrying
@export var catch_base_max_speed: float = 540.0      # Above this speed catching becomes much harder
@export var parry_safe_flank_min_y_offset: float = 125.0 # Avoid parrying into central box corridor
@export var parry_outward_speed_base: float = 210.0
@export var parry_outward_speed_scale: float = 0.24
@export var emergency_deflect_speed_base: float = 250.0
@export var rebound_danger_opponent_radius: float = 185.0

# F. Rebound Recovery
@export var rebound_claim_max_dist: float = 235.0    # Max distance from goal for GK to rush loose rebound
@export var rebound_defender_yield_margin: float = 28.0 # Yield to teammate defender if closer by this margin
@export var rebound_max_chase_ball_speed: float = 260.0 # Do not chase fast ball fleeing out of reach
@export var rebound_recovery_window: float = 1.15    # Duration GK monitors post-parry rebound state

# G. Distribution
@export var distribution_hold_min: float = 0.35      # Brief realistic composure pause after catch
@export var distribution_hold_max: float = 0.72      # Max hold before distributing
@export var short_pass_max_dist: float = 420.0
@export var medium_pass_max_dist: float = 780.0
@export var long_kick_min_dist: float = 650.0
@export var high_pressure_opponent_dist: float = 220.0
