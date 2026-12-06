class_name PlayerControlHUD
extends PanelContainer

## Phase 8 Controlled Player & Spectator Mode HUD Pill.
## Displays currently controlled player's name, shirt number, position,
## Career Pro vs. Teammate badge, subtle switch flash, set-piece aiming hint,
## and a clear Spectator Mode indicator when no eligible players remain.

var _name_label: Label = null
var _status_label: Label = null
var _box_style: StyleBoxFlat = null
var _flash_timer: float = 0.0
var _last_switch_count: int = 0
var _dirty_initialized: bool = false
var _last_is_spec: bool = false
var _last_spec_reason: String = ""
var _last_player_name: String = ""
var _last_shirt: int = -1
var _last_pos_code: String = ""
var _last_is_pro: bool = false
var _last_is_gk: bool = false
var _last_aim_active: bool = false
var _last_sp_type: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box_style = StyleBoxFlat.new()
	_box_style.bg_color = Color(0.05, 0.11, 0.17, 0.88)
	_box_style.border_width_left = 2
	_box_style.border_width_top = 2
	_box_style.border_width_right = 2
	_box_style.border_width_bottom = 2
	_box_style.border_color = Color(0.99, 0.84, 0.22, 0.92)
	_box_style.corner_radius_top_left = 4
	_box_style.corner_radius_top_right = 4
	_box_style.corner_radius_bottom_left = 4
	_box_style.corner_radius_bottom_right = 4
	_box_style.content_margin_left = 10
	_box_style.content_margin_right = 10
	_box_style.content_margin_top = 5
	_box_style.content_margin_bottom = 5
	add_theme_stylebox_override("panel", _box_style)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 2)
	add_child(vbox)

	_name_label = Label.new()
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.add_theme_font_size_override("font_size", 14)
	_name_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.30))
	_name_label.text = "CAREER PRO"
	vbox.add_child(_name_label)

	_status_label = Label.new()
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color(0.74, 0.88, 0.98))
	_status_label.text = "CAREER PRO  |  Q / TAB: SWITCH"
	vbox.add_child(_status_label)


func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _box_style != null:
			var t: float = clampf(_flash_timer / 0.35, 0.0, 1.0)
			_box_style.bg_color = Color(0.05, 0.11, 0.17, 0.88).lerp(Color(0.24, 0.32, 0.16, 0.96), t)


func update_from_state(state: Dictionary) -> void:
	if _name_label == null or _status_label == null or _box_style == null:
		return

	var sw_count: int = int(state.get("switch_count", 0))
	if sw_count != _last_switch_count:
		_last_switch_count = sw_count
		_flash_timer = 0.35

	var is_spec: bool = bool(state.get("is_spectator_mode", false))
	if is_spec:
		var spec_reason: String = str(state.get("spectator_reason", "No eligible player"))
		if _dirty_initialized and _last_is_spec and _last_spec_reason == spec_reason:
			return
		_dirty_initialized = true
		_last_is_spec = true
		_last_spec_reason = spec_reason
		_name_label.text = "SPECTATOR MODE"
		_name_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.38))
		_status_label.text = "MATCH WATCH  |  %s" % spec_reason
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.72))
		_box_style.border_color = Color(0.95, 0.28, 0.28, 0.95)
		return

	var p_name: String = str(state.get("player_name", "Player"))
	var shirt: int = int(state.get("shirt_number", 0))
	var pos_code: String = str(state.get("position_code", "CM"))
	var is_pro: bool = bool(state.get("is_career_pro", false))
	var is_gk: bool = bool(state.get("is_goalkeeper", false))
	var aim_active: bool = bool(state.get("set_piece_aim_active", false))
	var sp_type: String = str(state.get("active_set_piece_type", "SET PIECE")) if aim_active else ""

	if (
		_dirty_initialized
		and not _last_is_spec
		and _last_player_name == p_name
		and _last_shirt == shirt
		and _last_pos_code == pos_code
		and _last_is_pro == is_pro
		and _last_is_gk == is_gk
		and _last_aim_active == aim_active
		and _last_sp_type == sp_type
	):
		return

	_dirty_initialized = true
	_last_is_spec = false
	_last_player_name = p_name
	_last_shirt = shirt
	_last_pos_code = pos_code
	_last_is_pro = is_pro
	_last_is_gk = is_gk
	_last_aim_active = aim_active
	_last_sp_type = sp_type

	var prefix: String = "[PRO]" if is_pro else ("[GK]" if is_gk else "[TM]")
	_name_label.text = "%s %s  #%d [%s]" % [prefix, p_name, shirt, pos_code]

	if is_pro:
		_name_label.add_theme_color_override("font_color", Color(1.0, 0.89, 0.28))
		_box_style.border_color = Color(0.99, 0.84, 0.22, 0.95)
	elif is_gk:
		_name_label.add_theme_color_override("font_color", Color(0.45, 0.94, 1.0))
		_box_style.border_color = Color(0.32, 0.88, 1.0, 0.95)
	else:
		_name_label.add_theme_color_override("font_color", Color(0.76, 0.96, 1.0))
		_box_style.border_color = Color(0.35, 0.92, 0.65, 0.95)

	if aim_active:
		var sp_name: String = sp_type.replace("_", " ").to_upper()
		_status_label.text = "%s AIM  |  MOVE: AIM  |  Q: TAKER" % sp_name
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.55))
	elif is_pro:
		_status_label.text = "CAREER PRO  |  Q / TAB: SWITCH"
		_status_label.add_theme_color_override("font_color", Color(0.78, 0.88, 0.96))
	else:
		_status_label.text = "TEAMMATE CONTROL  |  Q / TAB: SWITCH"
		_status_label.add_theme_color_override("font_color", Color(0.68, 0.95, 0.82))
