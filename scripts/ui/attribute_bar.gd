class_name AttributeBar
extends HBoxContainer

## Reusable pixel-styled attribute row showing label, color-coded bar, and value.

@onready var _name_label: Label = $NameLabel
@onready var _bar: ProgressBar = $Bar
@onready var _value_label: Label = $ValueLabel

var _pending_name: String = ""
var _pending_value: int = 50


func _ready() -> void:
	if not _pending_name.is_empty():
		set_attribute(_pending_name, _pending_value)


func set_attribute(attr_name: String, value: int) -> void:
	_pending_name = attr_name
	_pending_value = clampi(value, 1, 100)
	if not is_node_ready():
		return
	_name_label.text = _pending_name
	_bar.min_value = 0
	_bar.max_value = 100
	_bar.value = _pending_value
	_value_label.text = str(_pending_value)

	var tint: Color = _get_tier_color(_pending_value)
	_bar.modulate = tint
	_value_label.add_theme_color_override("font_color", tint)


func _get_tier_color(val: int) -> Color:
	if val >= 80:
		return Color(0.24, 0.92, 0.56) # Elite emerald
	if val >= 65:
		return Color(0.42, 0.80, 1.0)  # Strong sky blue
	if val >= 50:
		return Color(0.98, 0.82, 0.28) # Solid gold
	return Color(0.95, 0.48, 0.36)     # Developing coral
