class_name MatchInput
extends Node

## Shared input abstraction unifying PC keyboard controls and Android touch controls.
## Gameplay entities read ONLY from MatchInput, keeping PC and Android logic identical.
## Phase 4 adds bounded shot/pass charge tracking & contextual modifiers while preserving
## 100% backward-compatible tap triggers for all existing PC/Android bindings and tests.

const ACTION_BUFFER_TIME: float = 0.14
const MAX_CHARGE_TIME: float = 0.85

var _virtual_move: Vector2 = Vector2.ZERO
var _virtual_sprint: bool = false
var _virtual_shield: bool = false

var _shoot_buffer: float = 0.0
var _pass_buffer: float = 0.0
var _tackle_buffer: float = 0.0
var _switch_buffer: float = 0.0

var _shoot_charging: bool = false
var _pass_charging: bool = false
var _shoot_charge_time: float = 0.0
var _pass_charge_time: float = 0.0
var _last_shoot_charge: float = 0.25
var _last_pass_charge: float = 0.0


func _process(delta: float) -> void:
	if _shoot_buffer > 0.0:
		_shoot_buffer = maxf(0.0, _shoot_buffer - delta)
	if _pass_buffer > 0.0:
		_pass_buffer = maxf(0.0, _pass_buffer - delta)
	if _tackle_buffer > 0.0:
		_tackle_buffer = maxf(0.0, _tackle_buffer - delta)
	if _switch_buffer > 0.0:
		_switch_buffer = maxf(0.0, _switch_buffer - delta)

	# Keyboard Shoot charge-on-hold, release-to-fire (tapping fires crisp normal shot)
	if Input.is_action_just_pressed("action_shoot"):
		_shoot_charging = true
		_shoot_charge_time = 0.0
	if _shoot_charging:
		_shoot_charge_time = minf(MAX_CHARGE_TIME, _shoot_charge_time + delta)
		if Input.is_action_just_released("action_shoot") or _shoot_charge_time >= MAX_CHARGE_TIME:
			_last_shoot_charge = clampf(_shoot_charge_time / MAX_CHARGE_TIME, 0.0, 1.0)
			_shoot_buffer = ACTION_BUFFER_TIME
			_shoot_charging = false
			_shoot_charge_time = 0.0

	# Keyboard Pass charge-on-hold (tap = ground, hold = driven/lofted)
	if Input.is_action_just_pressed("action_pass"):
		_pass_charging = true
		_pass_charge_time = 0.0
	if _pass_charging:
		_pass_charge_time = minf(MAX_CHARGE_TIME, _pass_charge_time + delta)
		if Input.is_action_just_released("action_pass") or _pass_charge_time >= MAX_CHARGE_TIME:
			_last_pass_charge = clampf(_pass_charge_time / MAX_CHARGE_TIME, 0.0, 1.0)
			_pass_buffer = ACTION_BUFFER_TIME
			_pass_charging = false
			_pass_charge_time = 0.0

	if Input.is_action_just_pressed("action_tackle"):
		_tackle_buffer = ACTION_BUFFER_TIME

	if Input.is_action_just_pressed("action_switch_player"):
		_switch_buffer = ACTION_BUFFER_TIME


func set_virtual_move(vec: Vector2) -> void:
	if vec.length() > 1.0:
		_virtual_move = vec.normalized()
	else:
		_virtual_move = vec


func set_virtual_sprint(held: bool) -> void:
	_virtual_sprint = held


func set_virtual_shield(held: bool) -> void:
	_virtual_shield = held


func start_virtual_shoot_charge() -> void:
	_shoot_charging = true
	_shoot_charge_time = 0.0


func release_virtual_shoot_charge() -> void:
	if _shoot_charging:
		_last_shoot_charge = clampf(_shoot_charge_time / MAX_CHARGE_TIME, 0.0, 1.0)
		_shoot_buffer = ACTION_BUFFER_TIME
		_shoot_charging = false
		_shoot_charge_time = 0.0


func start_virtual_pass_charge() -> void:
	_pass_charging = true
	_pass_charge_time = 0.0


func release_virtual_pass_charge() -> void:
	if _pass_charging:
		_last_pass_charge = clampf(_pass_charge_time / MAX_CHARGE_TIME, 0.0, 1.0)
		_pass_buffer = ACTION_BUFFER_TIME
		_pass_charging = false
		_pass_charge_time = 0.0


func trigger_virtual_shoot(charge_ratio: float = 0.25) -> void:
	_last_shoot_charge = clampf(charge_ratio, 0.0, 1.0)
	_shoot_buffer = ACTION_BUFFER_TIME
	_shoot_charging = false
	_shoot_charge_time = 0.0


func trigger_virtual_pass(charge_ratio: float = 0.0) -> void:
	_last_pass_charge = clampf(charge_ratio, 0.0, 1.0)
	_pass_buffer = ACTION_BUFFER_TIME
	_pass_charging = false
	_pass_charge_time = 0.0


func trigger_virtual_tackle() -> void:
	_tackle_buffer = ACTION_BUFFER_TIME


func trigger_virtual_switch() -> void:
	_switch_buffer = ACTION_BUFFER_TIME


func get_move_vector() -> Vector2:
	if _virtual_move.length_squared() > 0.01:
		return _virtual_move
	var kb: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if kb.length() > 1.0:
		return kb.normalized()
	return kb


func is_sprinting() -> bool:
	return _virtual_sprint or Input.is_action_pressed("action_sprint")


func is_shielding() -> bool:
	return _virtual_shield or Input.is_action_pressed("action_tackle")


func is_finesse_modifier() -> bool:
	return is_shielding()


func get_active_charge_ratio() -> float:
	if _shoot_charging:
		return clampf(_shoot_charge_time / MAX_CHARGE_TIME, 0.0, 1.0)
	if _pass_charging:
		return clampf(_pass_charge_time / MAX_CHARGE_TIME, 0.0, 1.0)
	return 0.0


func is_charging_shoot() -> bool:
	return _shoot_charging


func is_charging_pass() -> bool:
	return _pass_charging


func get_last_shoot_charge() -> float:
	return _last_shoot_charge


func get_last_pass_charge() -> float:
	return _last_pass_charge


func consume_shoot() -> bool:
	if _shoot_buffer > 0.0:
		_shoot_buffer = 0.0
		return true
	return false


func consume_pass() -> bool:
	if _pass_buffer > 0.0:
		_pass_buffer = 0.0
		return true
	return false


func consume_tackle() -> bool:
	if _tackle_buffer > 0.0:
		_tackle_buffer = 0.0
		return true
	return false


func consume_switch() -> bool:
	if _switch_buffer > 0.0:
		_switch_buffer = 0.0
		return true
	return false


func clear_buffers() -> void:
	_virtual_move = Vector2.ZERO
	_virtual_sprint = false
	_virtual_shield = false
	_shoot_buffer = 0.0
	_pass_buffer = 0.0
	_tackle_buffer = 0.0
	_switch_buffer = 0.0
	_shoot_charging = false
	_pass_charging = false
	_shoot_charge_time = 0.0
	_pass_charge_time = 0.0
	_last_shoot_charge = 0.25
	_last_pass_charge = 0.0
