extends Control

## Android Touch Controls overlay: Connects VirtualJoystick and Shoot/Pass/Sprint/Tackle
## buttons directly to the shared MatchInput instance (supporting tap & hold-to-charge).

@onready var _joystick: VirtualJoystick = $LeftMargin/VirtualJoystick
@onready var _shoot_btn: Button = $RightMargin/ActionGrid/ShootBtn
@onready var _pass_btn: Button = $RightMargin/ActionGrid/PassBtn
@onready var _sprint_btn: Button = $RightMargin/ActionGrid/SprintBtn
@onready var _tackle_btn: Button = $RightMargin/ActionGrid/TackleBtn
@onready var _switch_btn: Button = $SwitchMargin/SwitchBtn

var _match_input: MatchInput = null


func _ready() -> void:
	_joystick.direction_changed.connect(_on_joystick_changed)
	_shoot_btn.button_down.connect(_on_shoot_down)
	_shoot_btn.button_up.connect(_on_shoot_up)
	_pass_btn.button_down.connect(_on_pass_down)
	_pass_btn.button_up.connect(_on_pass_up)
	_tackle_btn.button_down.connect(_on_tackle_down)
	_tackle_btn.button_up.connect(_on_tackle_up)
	_sprint_btn.button_down.connect(_on_sprint_down)
	_sprint_btn.button_up.connect(_on_sprint_up)
	if _switch_btn != null:
		_switch_btn.pressed.connect(_on_switch_pressed)

	# Automatically enable on Android/iOS/touchscreen devices; toggleable on PC
	visible = OS.has_feature("android") or OS.has_feature("ios") or DisplayServer.is_touchscreen_available()


func bind_match_input(match_input: MatchInput) -> void:
	_match_input = match_input


func _on_joystick_changed(vec: Vector2) -> void:
	if _match_input != null:
		_match_input.set_virtual_move(vec)


func _on_shoot_down() -> void:
	if _match_input != null:
		_match_input.start_virtual_shoot_charge()


func _on_shoot_up() -> void:
	if _match_input != null:
		_match_input.release_virtual_shoot_charge()


func _on_pass_down() -> void:
	if _match_input != null:
		_match_input.start_virtual_pass_charge()


func _on_pass_up() -> void:
	if _match_input != null:
		_match_input.release_virtual_pass_charge()


func _on_tackle_down() -> void:
	if _match_input != null:
		_match_input.trigger_virtual_tackle()
		_match_input.set_virtual_shield(true)


func _on_tackle_up() -> void:
	if _match_input != null:
		_match_input.set_virtual_shield(false)


func _on_sprint_down() -> void:
	if _match_input != null:
		_match_input.set_virtual_sprint(true)


func _on_sprint_up() -> void:
	if _match_input != null:
		_match_input.set_virtual_sprint(false)


func _on_switch_pressed() -> void:
	if _match_input != null:
		_match_input.trigger_virtual_switch()
