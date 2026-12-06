class_name PlayerStaminaComponent
extends RefCounted

## Deterministic stamina & fatigue model for match locomotion.
## Guarantees:
## - Sprinting consumes stamina scaled by real PlayerData.stamina attribute.
## - Normal movement recovers stamina gradually; stationary rest recovers faster.
## - Standing stationary NEVER consumes stamina.
## - Low stamina and accumulated fatigue visibly reduce top speed & acceleration
##   while staying bounded so low-rated youth players remain responsive.

var stamina: float = 100.0
var fatigue: float = 0.0
var recovery_delay_timer: float = 0.0
var is_exhausted: bool = false
var is_sprinting_active: bool = false


func reset(initial_stamina: float = 100.0) -> void:
	stamina = clampf(initial_stamina, 0.0, 100.0)
	fatigue = 0.0
	recovery_delay_timer = 0.0
	is_exhausted = false
	is_sprinting_active = false


func add_stamina(amount: float, config: MovementConfig) -> void:
	var max_s: float = config.max_stamina if config != null else 100.0
	stamina = clampf(stamina + amount, 0.0, max_s)
	var recover_thresh: float = config.exhausted_recover_stamina if config != null else 20.0
	if stamina >= recover_thresh:
		is_exhausted = false


func can_sprint(want_sprint: bool, has_input: bool, is_shielding: bool, config: MovementConfig) -> bool:
	if not want_sprint or not has_input or is_shielding:
		return false
	if is_exhausted:
		return stamina >= config.exhausted_recover_stamina
	if is_sprinting_active:
		return stamina > config.sprint_exit_min_stamina
	return stamina >= config.sprint_enter_min_stamina


func step(
	is_sprinting: bool,
	is_shielding_moving: bool,
	is_stationary: bool,
	stamina_attr: int,
	delta: float,
	config: MovementConfig
) -> void:
	var dt: float = clampf(delta, 0.0, config.max_delta_step)
	if dt <= 0.0 or is_nan(dt) or is_inf(dt):
		return

	var attr: float = clampf(float(stamina_attr), 1.0, 100.0)
	is_sprinting_active = is_sprinting

	if is_sprinting and not is_stationary:
		# Sprint consumption (higher stamina attribute reduces drain)
		var drain: float = maxf(
			config.sprint_stamina_drain_min,
			config.sprint_stamina_drain_base - attr * config.stamina_attr_drain_reduction
		)
		stamina = maxf(0.0, stamina - drain * dt)
		recovery_delay_timer = config.recovery_delay_after_sprint
		# Fatigue accumulates gradually during intense exertion (mitigated by stamina attr)
		var fatigue_resist: float = lerpf(1.22, 0.72, attr / 100.0)
		fatigue = clampf(fatigue + config.fatigue_accumulation_rate * fatigue_resist * dt, 0.0, 1.0)
		if stamina <= config.sprint_exit_min_stamina:
			is_exhausted = true
		return

	if is_shielding_moving and not is_stationary:
		# Light exertion only when actively shielding while moving — never drains while idle
		var shield_drain: float = config.shield_stamina_drain * lerpf(1.15, 0.75, attr / 100.0)
		stamina = maxf(0.0, stamina - shield_drain * dt)
		if stamina <= config.sprint_exit_min_stamina:
			is_exhausted = true
		return

	# Non-sprinting: stationary rest recovers immediately and strongly; normal movement recovers steadily
	if recovery_delay_timer > 0.0:
		recovery_delay_timer = maxf(0.0, recovery_delay_timer - dt)

	var base_regen: float = config.stationary_recovery_rate if is_stationary else config.moving_recovery_rate
	var attr_bonus: float = attr * config.stamina_attr_recovery_bonus
	var delay_factor: float = 1.0 if is_stationary else (0.35 if recovery_delay_timer > 0.0 else (0.55 if is_exhausted else 1.0))
	var regen: float = (base_regen + attr_bonus) * delay_factor
	stamina = minf(config.max_stamina, stamina + regen * dt)

	# Fatigue recovers slowly when stationary or jogging easily
	var fatigue_recover_scale: float = 1.35 if is_stationary else 0.45
	fatigue = clampf(fatigue - config.fatigue_recovery_rate * fatigue_recover_scale * dt, 0.0, 1.0)

	if is_exhausted and stamina >= config.exhausted_recover_stamina:
		is_exhausted = false


func is_recovering() -> bool:
	return recovery_delay_timer > 0.0 or is_exhausted


func get_speed_multiplier(config: MovementConfig) -> float:
	var low_factor: float = 1.0
	if stamina < config.low_stamina_threshold:
		var t: float = clampf(stamina / maxf(1.0, config.low_stamina_threshold), 0.0, 1.0)
		low_factor = lerpf(config.low_stamina_min_speed_factor, 1.0, t)
	var fatigue_factor: float = 1.0 - fatigue * config.max_fatigue_speed_penalty
	return clampf(low_factor * fatigue_factor, 0.72, 1.0)


func get_accel_multiplier(config: MovementConfig) -> float:
	var low_factor: float = 1.0
	if stamina < config.low_stamina_threshold:
		var t: float = clampf(stamina / maxf(1.0, config.low_stamina_threshold), 0.0, 1.0)
		low_factor = lerpf(config.low_stamina_accel_factor, 1.0, t)
	var fatigue_factor: float = 1.0 - fatigue * (config.max_fatigue_speed_penalty * 0.8)
	return clampf(low_factor * fatigue_factor, 0.74, 1.0)
