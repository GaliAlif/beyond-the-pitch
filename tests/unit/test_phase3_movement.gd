extends SceneTree

## Phase 3 Automated Unit Test Suite — Realistic Responsive Player Movement System
## Covers all 20 required locomotion, stamina, attribute, dribbling, shielding,
## AI/user parity, determinism, numerical stability, and boundary test cases.
## Run via: Godot --headless --path . --script res://tests/unit/test_phase3_movement.gd

var _passed: int = 0
var _failed: int = 0
const DT: float = 1.0 / 60.0


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % label)
	else:
		_failed += 1
		printerr("  [FAIL] %s" % label)


class MockCarrier extends Node2D:
	var velocity: Vector2 = Vector2.ZERO
	var facing_dir: Vector2 = Vector2.RIGHT
	var dribbling_attr: int = 60
	var agility_attr: int = 60
	var is_sprinting: bool = false
	var is_shielding: bool = false
	var last_turn_stress: float = 0.0
	var is_goalkeeper: bool = false


func _initialize() -> void:
	print("=== BEYOND THE PITCH: Phase 3 Locomotion Unit Tests ===")
	_test_01_initial_acceleration()
	_test_02_max_speed()
	_test_03_natural_deceleration()
	_test_04_active_braking()
	_test_05_momentum_preservation()
	_test_06_turning_responsiveness()
	_test_07_turning_radius()
	_test_08_sprint_acceleration()
	_test_09_stamina_consumption()
	_test_10_stamina_recovery_and_idle_rule()
	_test_11_fatigue_effects()
	_test_12_attribute_scaling_player_data()
	_test_13_dribbling_movement()
	_test_14_ball_separation_sharp_turns()
	_test_15_shielding_movement()
	_test_16_ai_locomotion_parity()
	_test_17_user_locomotion_input_tiers()
	_test_18_numerical_stability()
	_test_19_deterministic_movement()
	_test_20_boundary_behavior()

	print("=== Phase 3 Unit Results: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_01_initial_acceleration() -> void:
	print("-- 01. Initial Acceleration --")
	var m := PlayerMovementComponent.new()
	m.reset(Vector2.RIGHT, 100.0)
	m.step(Vector2.RIGHT, false, false, false, 60, 60, 60, 60, 60, false, DT)
	var v1: float = m.velocity.length()
	for _i in range(8):
		m.step(Vector2.RIGHT, false, false, false, 60, 60, 60, 60, 60, false, DT)
	var v9: float = m.velocity.length()
	var max_run: float = PlayerMovementResolver.compute_max_run_speed(60, false, m.config)

	_assert(v1 > 5.0 and v1 < max_run * 0.35, "First tick accelerates smoothly from standstill (v1=%.1f)" % v1)
	_assert(v9 > v1 * 3.0 and v9 < max_run * 0.95, "Speed builds progressively without instant teleport (v9=%.1f / max=%.1f)" % [v9, max_run])


func _test_02_max_speed() -> void:
	print("-- 02. Max Speed --")
	var m := PlayerMovementComponent.new()
	m.reset(Vector2.RIGHT, 100.0)
	for _i in range(180):
		m.step(Vector2.RIGHT, false, false, false, 65, 60, 60, 60, 60, false, DT)
	var expected: float = PlayerMovementResolver.compute_max_run_speed(65, false, m.config)
	var spd: float = m.velocity.length()
	_assert(absf(spd - expected) < 2.0, "Normal run converges to pace-based max run speed (%.1f vs %.1f)" % [spd, expected])
	_assert(m.state == PlayerMovementState.State.RUNNING, "Steady full-stick movement settles in RUNNING state")


func _test_03_natural_deceleration() -> void:
	print("-- 03. Natural Deceleration --")
	var m := PlayerMovementComponent.new()
	m.reset(Vector2.RIGHT, 100.0)
	for _i in range(90):
		m.step(Vector2.RIGHT, false, false, false, 65, 60, 60, 60, 60, false, DT)
	var start_spd: float = m.velocity.length()

	m.step(Vector2.ZERO, false, false, false, 65, 60, 60, 60, 60, false, DT)
	var after_1_tick: float = m.velocity.length()
	_assert(after_1_tick < start_spd and after_1_tick > start_spd * 0.85, "Natural coasting preserves momentum instead of dead-stopping")

	var ticks: int = 1
	while m.velocity.length() > 0.01 and ticks < 120:
		m.step(Vector2.ZERO, false, false, false, 65, 60, 60, 60, 60, false, DT)
		ticks += 1
	_assert(m.velocity == Vector2.ZERO and ticks > 12 and ticks < 90, "Natural deceleration coasts cleanly to zero in %d ticks" % ticks)
	_assert(m.state == PlayerMovementState.State.IDLE, "Settled zero velocity enters IDLE state")


func _test_04_active_braking() -> void:
	print("-- 04. Active Braking --")
	var coast := PlayerMovementComponent.new()
	var brake := PlayerMovementComponent.new()
	coast.reset(Vector2.RIGHT, 100.0)
	brake.reset(Vector2.RIGHT, 100.0)

	for _i in range(100):
		coast.step(Vector2.RIGHT, true, false, false, 70, 65, 65, 70, 60, false, DT)
		brake.step(Vector2.RIGHT, true, false, false, 70, 65, 65, 70, 60, false, DT)

	# Coast with zero input vs actively brake with opposite input
	var saw_braking_state: bool = false
	for _i in range(10):
		coast.step(Vector2.ZERO, false, false, false, 70, 65, 65, 70, 60, false, DT)
		brake.step(Vector2.LEFT, false, false, false, 70, 65, 65, 70, 60, false, DT)
		if brake.state == PlayerMovementState.State.BRAKING:
			saw_braking_state = true

	_assert(saw_braking_state, "Opposite input at sprint speed enters BRAKING state")
	_assert(brake.velocity.x < coast.velocity.x - 40.0, "Active braking slows forward velocity significantly faster than coasting (brake=%.1f vs coast=%.1f)" % [brake.velocity.x, coast.velocity.x])


func _test_05_momentum_preservation() -> void:
	print("-- 05. Momentum Preservation --")
	var m := PlayerMovementComponent.new()
	m.reset(Vector2.RIGHT, 100.0)
	for _i in range(100):
		m.step(Vector2.RIGHT, true, false, false, 70, 65, 65, 70, 60, false, DT)
	var sprint_spd: float = m.velocity.length()
	var run_spd: float = PlayerMovementResolver.compute_max_run_speed(70, false, m.config)

	# Release sprint while keeping move input forward: speed should bleed down smoothly, not snap
	m.step(Vector2.RIGHT, false, false, false, 70, 65, 65, 70, 60, false, DT)
	var after_release: float = m.velocity.length()
	_assert(after_release > run_spd + 15.0 and after_release < sprint_spd, "Releasing sprint preserves forward momentum smoothly (%.1f between %.1f and %.1f)" % [after_release, run_spd, sprint_spd])


func _test_06_turning_responsiveness() -> void:
	print("-- 06. Turning Responsiveness --")
	var low_agi := PlayerMovementComponent.new()
	var high_agi := PlayerMovementComponent.new()
	low_agi.reset(Vector2.RIGHT, 100.0)
	high_agi.reset(Vector2.RIGHT, 100.0)

	# Build steady running speed, then cut 90 degrees downward
	for _i in range(45):
		low_agi.step(Vector2.RIGHT, false, false, false, 65, 35, 60, 65, 60, false, DT)
		high_agi.step(Vector2.RIGHT, false, false, false, 65, 92, 60, 65, 60, false, DT)

	for _i in range(5):
		low_agi.step(Vector2.DOWN, false, false, false, 65, 35, 60, 65, 60, false, DT)
		high_agi.step(Vector2.DOWN, false, false, false, 65, 92, 60, 65, 60, false, DT)

	var low_align: float = low_agi.facing_dir.dot(Vector2.DOWN)
	var high_align: float = high_agi.facing_dir.dot(Vector2.DOWN)
	_assert(low_align > 0.25 and high_align > low_align + 0.12, "High agility rotates toward target direction faster than low agility (high=%.3f vs low=%.3f)" % [high_align, low_align])


func _test_07_turning_radius() -> void:
	print("-- 07. Turning Radius --")
	var slow_m := PlayerMovementComponent.new()
	var fast_m := PlayerMovementComponent.new()
	slow_m.reset(Vector2.RIGHT, 100.0)
	fast_m.reset(Vector2.RIGHT, 100.0)

	# Slow jog vs full sprint, then turn 90 degrees down and measure forward drift (turning radius proxy)
	for _i in range(90):
		slow_m.step(Vector2.RIGHT * 0.55, false, false, false, 70, 65, 60, 75, 60, false, DT)
		fast_m.step(Vector2.RIGHT, true, false, false, 70, 65, 60, 75, 60, false, DT)

	var slow_drift_x: float = 0.0
	var fast_drift_x: float = 0.0
	var saw_turn_state: bool = false
	for _i in range(24):
		slow_m.step(Vector2.DOWN * 0.55, false, false, false, 70, 65, 60, 75, 60, false, DT)
		fast_m.step(Vector2.DOWN, true, false, false, 70, 65, 60, 75, 60, false, DT)
		slow_drift_x += slow_m.velocity.x * DT
		fast_drift_x += fast_m.velocity.x * DT
		if fast_m.state == PlayerMovementState.State.TURNING:
			saw_turn_state = true

	_assert(saw_turn_state, "High-speed 90-degree cut enters TURNING state")
	_assert(fast_drift_x > slow_drift_x * 1.8, "Sprinting has a wider physical turning radius than jogging (fast_drift=%.1f vs slow_drift=%.1f)" % [fast_drift_x, slow_drift_x])


func _test_08_sprint_acceleration() -> void:
	print("-- 08. Sprint Acceleration --")
	var m := PlayerMovementComponent.new()
	m.reset(Vector2.RIGHT, 100.0)
	for _i in range(100):
		m.step(Vector2.RIGHT, false, false, false, 70, 65, 60, 70, 60, false, DT)
	var run_spd: float = m.velocity.length()

	for _i in range(60):
		m.step(Vector2.RIGHT, true, false, false, 70, 65, 60, 70, 60, false, DT)
	var sprint_spd: float = m.velocity.length()

	_assert(sprint_spd > run_spd * 1.24, "Sprint accelerates clearly above running speed (sprint=%.1f vs run=%.1f)" % [sprint_spd, run_spd])
	_assert(m.state == PlayerMovementState.State.SPRINTING, "Full sprint enters SPRINTING state")


func _test_09_stamina_consumption() -> void:
	print("-- 09. Stamina Consumption --")
	var low_sta := PlayerMovementComponent.new()
	var high_sta := PlayerMovementComponent.new()
	low_sta.reset(Vector2.RIGHT, 100.0)
	high_sta.reset(Vector2.RIGHT, 100.0)

	for _i in range(120): # 2 seconds of sprinting
		low_sta.step(Vector2.RIGHT, true, false, false, 70, 60, 60, 35, 60, false, DT)
		high_sta.step(Vector2.RIGHT, true, false, false, 70, 60, 60, 92, 60, false, DT)

	_assert(low_sta.stamina_component.stamina < 80.0, "Sprinting visibly consumes stamina (low_sta=%.1f)" % low_sta.stamina_component.stamina)
	_assert(high_sta.stamina_component.stamina > low_sta.stamina_component.stamina + 8.0, "Higher stamina attribute drains slower (high=%.1f vs low=%.1f)" % [high_sta.stamina_component.stamina, low_sta.stamina_component.stamina])


func _test_10_stamina_recovery_and_idle_rule() -> void:
	print("-- 10. Stamina Recovery & Stationary Non-Drain Rule --")
	var idle_m := PlayerMovementComponent.new()
	var jog_m := PlayerMovementComponent.new()
	idle_m.reset(Vector2.RIGHT, 50.0)
	jog_m.reset(Vector2.RIGHT, 50.0)

	# Standing still with sprint key held MUST NEVER drain stamina
	for _i in range(90):
		idle_m.step(Vector2.ZERO, true, false, false, 60, 60, 60, 60, 60, false, DT)
		jog_m.step(Vector2.RIGHT * 0.6, false, false, false, 60, 60, 60, 60, 60, false, DT)

	_assert(idle_m.stamina_component.stamina > 70.0, "Stationary player never drains stamina and recovers strongly (%.1f)" % idle_m.stamina_component.stamina)
	_assert(jog_m.stamina_component.stamina > 55.0, "Normal jogging recovers stamina gradually (%.1f)" % jog_m.stamina_component.stamina)
	_assert(idle_m.stamina_component.stamina > jog_m.stamina_component.stamina + 5.0, "Stationary rest recovers faster than moving (idle=%.1f vs jog=%.1f)" % [idle_m.stamina_component.stamina, jog_m.stamina_component.stamina])


func _test_11_fatigue_effects() -> void:
	print("-- 11. Fatigue Effects --")
	var fresh := PlayerMovementComponent.new()
	var tired := PlayerMovementComponent.new()
	fresh.reset(Vector2.RIGHT, 100.0)
	tired.reset(Vector2.RIGHT, 8.0)
	tired.stamina_component.fatigue = 0.65
	tired.stamina_component.is_exhausted = true

	for _i in range(60):
		fresh.step(Vector2.RIGHT, true, false, false, 70, 65, 60, 60, 60, false, DT)
		tired.step(Vector2.RIGHT, true, false, false, 70, 65, 60, 60, 60, false, DT)

	_assert(not tired.is_sprinting, "Exhausted player cannot immediately sprint below entry threshold")
	_assert(tired.velocity.length() < fresh.velocity.length() * 0.75, "Low stamina + fatigue noticeably reduces effective top speed (tired=%.1f vs fresh=%.1f)" % [tired.velocity.length(), fresh.velocity.length()])
	_assert(tired.velocity.length() > 120.0, "Fatigued player remains playable and responsive, never frozen (%.1f)" % tired.velocity.length())


func _test_12_attribute_scaling_player_data() -> void:
	print("-- 12. Real PlayerData Attribute Scaling --")
	var youth := PlayerData.new()
	youth.pace = 45
	youth.agility = 45
	youth.strength = 42
	youth.stamina = 48
	youth.dribbling = 44

	var elite := PlayerData.new()
	elite.pace = 90
	elite.agility = 90
	elite.strength = 88
	elite.stamina = 90
	elite.dribbling = 90

	var m_youth := PlayerMovementComponent.new()
	var m_elite := PlayerMovementComponent.new()
	m_youth.reset(Vector2.RIGHT, 100.0)
	m_elite.reset(Vector2.RIGHT, 100.0)

	for _i in range(90):
		m_youth.step_from_player_data(Vector2.RIGHT, true, true, false, youth, false, DT)
		m_elite.step_from_player_data(Vector2.RIGHT, true, true, false, elite, false, DT)

	_assert(m_elite.velocity.length() > m_youth.velocity.length() + 45.0, "Elite PlayerData outpaces youth PlayerData clearly (elite=%.1f vs youth=%.1f)" % [m_elite.velocity.length(), m_youth.velocity.length()])
	_assert(m_youth.velocity.length() > 160.0, "Low-rated youth PlayerData stays responsive and fun (youth=%.1f)" % m_youth.velocity.length())
	_assert(m_elite.stamina_component.stamina > m_youth.stamina_component.stamina + 6.0, "Elite stamina drains less than youth stamina")


func _test_13_dribbling_movement() -> void:
	print("-- 13. Dribbling Movement --")
	var off_ball := PlayerMovementComponent.new()
	var low_drib := PlayerMovementComponent.new()
	var high_drib := PlayerMovementComponent.new()
	off_ball.reset(Vector2.RIGHT, 100.0)
	low_drib.reset(Vector2.RIGHT, 100.0)
	high_drib.reset(Vector2.RIGHT, 100.0)

	for _i in range(90):
		off_ball.step(Vector2.RIGHT, false, false, false, 70, 65, 60, 70, 60, false, DT)
		low_drib.step(Vector2.RIGHT, false, true, false, 70, 65, 60, 70, 35, false, DT)
		high_drib.step(Vector2.RIGHT, false, true, false, 70, 65, 60, 70, 92, false, DT)

	_assert(low_drib.velocity.length() < off_ball.velocity.length() * 0.92, "Carrying the ball reduces top movement speed")
	_assert(high_drib.velocity.length() > low_drib.velocity.length() + 10.0, "Higher dribbling attribute retains more ball-carrying speed (high=%.1f vs low=%.1f)" % [high_drib.velocity.length(), low_drib.velocity.length()])


func _test_14_ball_separation_sharp_turns() -> void:
	print("-- 14. Ball Separation During Sharp Turns --")
	var ball_cfg := BallPhysicsConfig.new()

	# Low-dribbling sprinter cutting sharply 135 degrees should trigger loose-ball separation
	var low_carrier := MockCarrier.new()
	low_carrier.position = PitchGeometry.CENTER_SPOT
	low_carrier.dribbling_attr = 30
	low_carrier.agility_attr = 35
	var low_move := PlayerMovementComponent.new()
	low_move.reset(Vector2.RIGHT, 100.0)
	var low_phys := BallPhysicsComponent.new()
	low_phys.reset(low_carrier.position + Vector2(18.0, 0.0))
	var low_ctrl := BallControlSystem.new()
	low_ctrl.attempt_trap(low_phys, low_carrier, {"first_touch": 60, "dribbling": 30, "composure": 50, "agility": 35}, ball_cfg, true)

	# High-dribbling agile player doing the same maneuver
	var high_carrier := MockCarrier.new()
	high_carrier.position = PitchGeometry.CENTER_SPOT
	high_carrier.dribbling_attr = 95
	high_carrier.agility_attr = 95
	var high_move := PlayerMovementComponent.new()
	high_move.reset(Vector2.RIGHT, 100.0)
	var high_phys := BallPhysicsComponent.new()
	high_phys.reset(high_carrier.position + Vector2(18.0, 0.0))
	var high_ctrl := BallControlSystem.new()
	high_ctrl.attempt_trap(high_phys, high_carrier, {"first_touch": 95, "dribbling": 95, "composure": 90, "agility": 95}, ball_cfg, true)

	# Sprint straight for 0.8s
	for _i in range(48):
		low_move.step(Vector2.RIGHT, true, true, false, 78, 35, 55, 80, 30, false, DT)
		low_carrier.velocity = low_move.velocity
		low_carrier.facing_dir = low_move.facing_dir
		low_carrier.is_sprinting = low_move.is_sprinting
		low_carrier.last_turn_stress = low_move.last_turn_stress
		low_carrier.position += low_move.velocity * DT
		low_ctrl.step_controlled_dribble(low_phys, DT, ball_cfg)
		low_phys.step(DT, ball_cfg, false)

		high_move.step(Vector2.RIGHT, true, true, false, 78, 95, 70, 80, 95, false, DT)
		high_carrier.velocity = high_move.velocity
		high_carrier.facing_dir = high_move.facing_dir
		high_carrier.is_sprinting = high_move.is_sprinting
		high_carrier.last_turn_stress = high_move.last_turn_stress
		high_carrier.position += high_move.velocity * DT
		high_ctrl.step_controlled_dribble(high_phys, DT, ball_cfg)
		high_phys.step(DT, ball_cfg, false)

	# Execute sharp 120-degree cut while still sprinting
	var cut_dir := Vector2(-0.5, 0.866).normalized()
	var low_lost: bool = false
	var low_peak_stress: float = 0.0
	var high_peak_stress: float = 0.0
	var low_max_sep: float = 0.0
	var high_max_sep: float = 0.0

	for _i in range(34):
		low_move.step(cut_dir, true, low_ctrl.owner_player != null, false, 78, 35, 55, 80, 30, false, DT)
		low_carrier.velocity = low_move.velocity
		low_carrier.facing_dir = low_move.facing_dir
		low_carrier.is_sprinting = low_move.is_sprinting
		low_carrier.last_turn_stress = low_move.last_turn_stress
		low_carrier.position += low_move.velocity * DT
		low_peak_stress = maxf(low_peak_stress, low_move.last_turn_stress)
		var res_low: Dictionary = low_ctrl.step_controlled_dribble(low_phys, DT, ball_cfg)
		low_phys.step(DT, ball_cfg, false)
		low_max_sep = maxf(low_max_sep, low_carrier.position.distance_to(low_phys.position))
		if bool(res_low.get("lost_control", false)) or low_ctrl.owner_player == null:
			low_lost = true

		high_move.step(cut_dir, true, high_ctrl.owner_player != null, false, 78, 95, 70, 80, 95, false, DT)
		high_carrier.velocity = high_move.velocity
		high_carrier.facing_dir = high_move.facing_dir
		high_carrier.is_sprinting = high_move.is_sprinting
		high_carrier.last_turn_stress = high_move.last_turn_stress
		high_carrier.position += high_move.velocity * DT
		high_peak_stress = maxf(high_peak_stress, high_move.last_turn_stress)
		high_ctrl.step_controlled_dribble(high_phys, DT, ball_cfg)
		high_phys.step(DT, ball_cfg, false)
		high_max_sep = maxf(high_max_sep, high_carrier.position.distance_to(high_phys.position))

	_assert(low_peak_stress > high_peak_stress + 0.15, "Low dribbling suffers greater sharp-turn ball stress than high dribbling (low=%.2f vs high=%.2f)" % [low_peak_stress, high_peak_stress])
	_assert(low_lost and high_ctrl.owner_player == high_carrier, "Sharp sprint cut triggers loose-ball transition for low dribbler while elite dribbler retains possession (low_lost=%s, low_sep=%.1f vs high_sep=%.1f)" % [str(low_lost), low_max_sep, high_max_sep])
	low_carrier.free()
	high_carrier.free()


func _test_15_shielding_movement() -> void:
	print("-- 15. Shielding Movement --")
	var normal := PlayerMovementComponent.new()
	var weak_shield := PlayerMovementComponent.new()
	var strong_shield := PlayerMovementComponent.new()
	normal.reset(Vector2.RIGHT, 100.0)
	weak_shield.reset(Vector2.RIGHT, 100.0)
	strong_shield.reset(Vector2.RIGHT, 100.0)

	for _i in range(90):
		normal.step(Vector2.RIGHT, true, true, false, 65, 65, 65, 70, 65, false, DT)
		weak_shield.step(Vector2.RIGHT, true, true, true, 65, 65, 35, 70, 65, false, DT)
		strong_shield.step(Vector2.RIGHT, true, true, true, 65, 65, 92, 70, 65, false, DT)

	_assert(weak_shield.state == PlayerMovementState.State.SHIELDING and not weak_shield.is_sprinting, "Shielding enters SHIELDING state and disables sprinting")
	_assert(weak_shield.velocity.length() < normal.velocity.length() * 0.55, "Shielding significantly reduces mobility (shield=%.1f vs normal=%.1f)" % [weak_shield.velocity.length(), normal.velocity.length()])
	_assert(strong_shield.velocity.length() > weak_shield.velocity.length() + 4.0, "Higher strength grants better shielding mobility (strong=%.1f vs weak=%.1f)" % [strong_shield.velocity.length(), weak_shield.velocity.length()])


func _test_16_ai_locomotion_parity() -> void:
	print("-- 16. AI Locomotion Shared Kinematics --")
	# Simulate an AI chase decision feeding normalized desired direction into shared PlayerMovementComponent
	var ai_move := PlayerMovementComponent.new()
	var pos: Vector2 = Vector2(500.0, 680.0)
	var target: Vector2 = Vector2(920.0, 740.0)
	ai_move.reset(Vector2.RIGHT, 100.0)

	var max_step_jump: float = 0.0
	for _i in range(120):
		var diff: Vector2 = target - pos
		var dir: Vector2 = diff.normalized() if diff.length() > 6.0 else Vector2.ZERO
		ai_move.step(dir, diff.length() > 60.0, false, false, 66, 62, 60, 68, 60, false, DT)
		var step_dist: float = ai_move.velocity.length() * DT
		max_step_jump = maxf(max_step_jump, step_dist)
		pos += ai_move.velocity * DT

	_assert(pos.distance_to(target) < 28.0, "AI converges smoothly onto target via shared PlayerMovementComponent (dist=%.1f)" % pos.distance_to(target))
	_assert(max_step_jump < ai_move.config.max_speed_cap * DT + 0.1, "AI never teleports or exceeds physical speed cap (max_jump=%.2f)" % max_step_jump)


func _test_17_user_locomotion_input_tiers() -> void:
	print("-- 17. User Locomotion Input Tiers & Shield Input --")
	var walk_m := PlayerMovementComponent.new()
	var jog_m := PlayerMovementComponent.new()
	var run_m := PlayerMovementComponent.new()
	walk_m.reset(Vector2.RIGHT, 100.0)
	jog_m.reset(Vector2.RIGHT, 100.0)
	run_m.reset(Vector2.RIGHT, 100.0)

	for _i in range(90):
		walk_m.step(Vector2(0.32, 0.0), false, false, false, 65, 65, 60, 65, 60, false, DT)
		jog_m.step(Vector2(0.68, 0.0), false, false, false, 65, 65, 60, 65, 60, false, DT)
		run_m.step(Vector2(1.0, 0.0), false, false, false, 65, 65, 60, 65, 60, false, DT)

	_assert(walk_m.state == PlayerMovementState.State.WALKING, "Partial stick (0.32) produces WALKING state (got %s)" % walk_m.get_state_name())
	_assert(jog_m.state == PlayerMovementState.State.JOGGING, "Moderate stick (0.68) produces JOGGING state (got %s)" % jog_m.get_state_name())
	_assert(run_m.state == PlayerMovementState.State.RUNNING, "Full stick (1.0) produces RUNNING state (got %s)" % run_m.get_state_name())
	_assert(walk_m.velocity.length() < jog_m.velocity.length() and jog_m.velocity.length() < run_m.velocity.length(), "Speed tiers strictly monotonic: walk < jog < run (%.1f < %.1f < %.1f)" % [walk_m.velocity.length(), jog_m.velocity.length(), run_m.velocity.length()])

	var inp := MatchInput.new()
	inp.set_virtual_shield(true)
	_assert(inp.is_shielding(), "MatchInput virtual shield activates shielding")
	inp.clear_buffers()
	_assert(not inp.is_shielding(), "MatchInput clear_buffers resets virtual shield")
	inp.free()


func _test_18_numerical_stability() -> void:
	print("-- 18. Numerical Stability --")
	var m := PlayerMovementComponent.new()
	m.reset(Vector2.RIGHT, 100.0)

	# Zero, negative, huge delta, NaN, and Inf inputs must never produce NaN/Inf or blow up speed
	m.step(Vector2(NAN, INF), true, false, false, 80, 80, 80, 80, 80, false, 0.0)
	m.step(Vector2(10000.0, -10000.0), true, false, false, 80, 80, 80, 80, 80, false, -0.5)
	m.step(Vector2.RIGHT, true, false, false, 999, 999, 999, 999, 999, false, 5.0)
	m.velocity = Vector2(NAN, NAN)
	m.facing_dir = Vector2.ZERO
	m.step(Vector2.UP, false, false, false, -10, -10, -10, -10, -10, false, DT)

	var finite_vel: bool = not (is_nan(m.velocity.x) or is_nan(m.velocity.y) or is_inf(m.velocity.x) or is_inf(m.velocity.y))
	var finite_face: bool = not (is_nan(m.facing_dir.x) or is_nan(m.facing_dir.y) or is_inf(m.facing_dir.x) or is_inf(m.facing_dir.y))
	_assert(finite_vel and m.velocity.length() <= m.config.max_speed_cap + 0.01, "Velocity stays finite and capped under extreme/NaN inputs")
	_assert(finite_face and absf(m.facing_dir.length() - 1.0) < 0.01, "Facing direction stays unit-normalized and finite")


func _test_19_deterministic_movement() -> void:
	print("-- 19. Deterministic Movement --")
	var a := PlayerMovementComponent.new()
	var b := PlayerMovementComponent.new()
	a.reset(Vector2.RIGHT, 100.0)
	b.reset(Vector2.RIGHT, 100.0)

	var pos_a: Vector2 = PitchGeometry.CENTER_SPOT
	var pos_b: Vector2 = PitchGeometry.CENTER_SPOT

	for i in range(180):
		var inp: Vector2 = Vector2.RIGHT
		var sprint: bool = i < 70
		var shield: bool = i >= 120 and i < 150
		if i >= 70 and i < 120:
			inp = Vector2(-0.4, 0.9).normalized()
		elif i >= 150:
			inp = Vector2.ZERO
		a.step(inp, sprint, i < 150, shield, 72, 68, 64, 70, 66, false, DT)
		b.step(inp, sprint, i < 150, shield, 72, 68, 64, 70, 66, false, DT)
		pos_a += a.velocity * DT
		pos_b += b.velocity * DT

	_assert(pos_a == pos_b and a.velocity == b.velocity and a.facing_dir == b.facing_dir, "Identical input streams yield bit-identical trajectories")
	_assert(a.state == b.state and a.stamina_component.stamina == b.stamina_component.stamina and a.stamina_component.fatigue == b.stamina_component.fatigue, "Identical input streams yield bit-identical state, stamina, and fatigue")


func _test_20_boundary_behavior() -> void:
	print("-- 20. Pitch Boundary Behavior --")
	var m := PlayerMovementComponent.new()
	m.reset(Vector2.RIGHT, 100.0)
	var pos: Vector2 = Vector2(PitchGeometry.PITCH_RECT.end.x - 20.0, PitchGeometry.PITCH_RECT.position.y + 20.0)

	# Sprint straight into top-right corner and clamp via PitchGeometry (matching MatchFootballer._clamp_to_pitch)
	for _i in range(90):
		m.step(Vector2(1.0, -1.0).normalized(), true, false, false, 85, 75, 70, 80, 70, false, DT)
		pos = PitchGeometry.clamp_to_pitch(pos + m.velocity * DT, 12.0)

	var inside_x: bool = pos.x >= PitchGeometry.PITCH_RECT.position.x + 12.0 - 0.01 and pos.x <= PitchGeometry.PITCH_RECT.end.x - 12.0 + 0.01
	var inside_y: bool = pos.y >= PitchGeometry.PITCH_RECT.position.y + 12.0 - 0.01 and pos.y <= PitchGeometry.PITCH_RECT.end.y - 12.0 + 0.01
	_assert(inside_x and inside_y, "Player clamped cleanly inside PitchGeometry boundaries at corner (pos=%s)" % str(pos))
	_assert(not is_nan(m.velocity.x) and not is_nan(m.velocity.y), "Boundary clamping keeps velocity finite and stable")
