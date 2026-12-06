class_name BallPhysicsConfig
extends Resource

## Centralized tunable parameters for the 2.5D top-down football physics model.

# Geometry & collision
@export var ball_radius: float = 9.0
@export var goalpost_radius: float = 8.0
@export var crossbar_height: float = 68.0

# Ground kinematics
@export var ground_friction: float = 260.0        # Linear turf rolling deceleration (units/s^2)
@export var rolling_drag: float = 0.48            # Velocity-proportional rolling resistance (1/s)
@export var stop_speed_threshold: float = 8.5     # Speed below which grounded ball comes to rest
@export var ground_height_epsilon: float = 0.5    # Altitude considered touching turf

# Aerial kinematics
@export var gravity: float = 980.0                # Vertical gravity acceleration (units/s^2)
@export var air_drag: float = 0.16                # Aerodynamic drag in flight (1/s)
@export var max_horizontal_speed: float = 1150.0  # Numerical stability speed cap
@export var max_vertical_speed: float = 760.0     # Numerical stability VZ cap
@export var max_height: float = 300.0             # Ceiling cap

# Bounce & restitution
@export var bounce_restitution: float = 0.56         # Vertical energy retained per turf bounce
@export var bounce_horizontal_retention: float = 0.87 # Horizontal speed retained on turf bounce
@export var min_bounce_vz: float = 62.0              # Below this impact VZ, ball settles on ground
@export var boundary_restitution: float = 0.68       # Sideline/endline bounce retention
@export var goalpost_restitution: float = 0.78       # Post/crossbar elastic rebound
@export var player_deflection_restitution: float = 0.52

# Spin (Magnus & bounce coupling)
# spin.x: +topspin / -backspin in [-1, 1]
# spin.y: +right-curve / -left-curve sidespin in [-1, 1]
@export var max_spin: float = 1.0
@export var sidespin_magnus_accel: float = 240.0
@export var topspin_gravity_factor: float = 165.0
@export var backspin_lift_factor: float = 130.0
@export var spin_bounce_forward_factor: float = 52.0
@export var spin_bounce_lateral_factor: float = 36.0
@export var spin_decay_air: float = 0.42
@export var spin_decay_ground: float = 2.6

# Control, trapping & independent dribbling
@export var dribble_touch_interval: float = 0.16     # Minimum time between discrete dribble taps
@export var dribble_lead_distance: float = 19.0      # Ideal dribble pocket ahead of carrier
@export var dribble_max_control_distance: float = 38.0 # Beyond this distance ball becomes loose
@export var trap_radius: float = 25.0                # Outfielder trap/control reach
@export var gk_trap_radius: float = 34.0             # Goalkeeper reach radius
@export var trap_max_height: float = 44.0            # Max ball height an outfielder can trap
@export var gk_reach_height: float = 70.0            # Max ball height a goalkeeper can reach
@export var contest_lock_time: float = 0.16          # Brief lock preventing frame-to-frame steal oscillation
@export var player_body_radius: float = 14.0         # Body collision radius for deflections
