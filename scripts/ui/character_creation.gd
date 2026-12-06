extends Control

## Character Creation scene: Creates a new footballer with position-dependent
## starting attributes and live overall rating calculation.

const ATTRIBUTE_BAR_SCENE: PackedScene = preload("res://scenes/ui/attribute_bar.tscn")
const USER_SPRITE: Texture2D = preload("res://assets/sprites/player_user.png")
const GK_SPRITE: Texture2D = preload("res://assets/sprites/player_gk.png")

const RANDOM_NAMES: Array[String] = [
	"Bima Pratama", "Rizky Mahendra", "Dimas Saputra", "Fajar Nugroho",
	"Ardi Kurniawan", "Naufal Hidayat", "Bagas Wijaya", "Satria Ramadhan"
]

const POSITION_ROLES: Dictionary = {
	"ST": "Striker - Clinical finisher leading the attacking line.",
	"LW": "Left Winger - Explosive wide dribbler cutting inside.",
	"RW": "Right Winger - Pacey flank attacker creating chances.",
	"CAM": "Attacking Midfielder - Creative playmaker behind the striker.",
	"CM": "Central Midfielder - Box-to-box engine controlling tempo.",
	"CDM": "Defensive Midfielder - Shield in front of defense breaking play.",
	"CB": "Center Back - Commanding defender dominating duels.",
	"LB": "Left Back - Energetic fullback defending and overlapping.",
	"RB": "Right Back - Dynamic fullback locking down the flank.",
	"GK": "Goalkeeper - Last line of defense with sharp reflexes."
}

@onready var _name_input: LineEdit = $Margin/RootVBox/ContentHBox/FormPanel/FormVBox/NameRow/NameInput
@onready var _random_name_btn: Button = $Margin/RootVBox/ContentHBox/FormPanel/FormVBox/NameRow/RandomButton
@onready var _age_spin: SpinBox = $Margin/RootVBox/ContentHBox/FormPanel/FormVBox/AgeInput
@onready var _nationality_input: LineEdit = $Margin/RootVBox/ContentHBox/FormPanel/FormVBox/NationalityInput
@onready var _position_option: OptionButton = $Margin/RootVBox/ContentHBox/FormPanel/FormVBox/PositionOption
@onready var _foot_option: OptionButton = $Margin/RootVBox/ContentHBox/FormPanel/FormVBox/FootOption
@onready var _role_desc_label: Label = $Margin/RootVBox/ContentHBox/FormPanel/FormVBox/RoleDescLabel
@onready var _club_info_label: Label = $Margin/RootVBox/ContentHBox/FormPanel/FormVBox/ClubInfoLabel
@onready var _error_label: Label = $Margin/RootVBox/ContentHBox/FormPanel/FormVBox/ErrorLabel
@onready var _back_button: Button = $Margin/RootVBox/FooterHBox/BackButton
@onready var _start_button: Button = $Margin/RootVBox/FooterHBox/StartButton

@onready var _preview_sprite: TextureRect = $Margin/RootVBox/ContentHBox/PreviewPanel/PreviewVBox/PreviewHeader/SpritePreview
@onready var _preview_name_label: Label = $Margin/RootVBox/ContentHBox/PreviewPanel/PreviewVBox/PreviewHeader/IdentityVBox/PreviewNameLabel
@onready var _preview_meta_label: Label = $Margin/RootVBox/ContentHBox/PreviewPanel/PreviewVBox/PreviewHeader/IdentityVBox/PreviewMetaLabel
@onready var _ovr_value_label: Label = $Margin/RootVBox/ContentHBox/PreviewPanel/PreviewVBox/PreviewHeader/OvrBox/OvrValueLabel
@onready var _attr_grid: GridContainer = $Margin/RootVBox/ContentHBox/PreviewPanel/PreviewVBox/AttrScroll/AttrGrid

var _preview_player: PlayerData = null
var _attribute_bars: Dictionary = {}


func _ready() -> void:
	_populate_options()
	_build_attribute_preview_grid()

	_name_input.text = "Bima Pratama"
	_age_spin.value = 16
	_nationality_input.text = "Indonesia"

	var starter_club: Dictionary = CareerManager.get_starter_club()
	_club_info_label.text = "Starting Club: %s (%s) • Wage: $%d/wk" % [
		str(starter_club.get("name", "Garuda Youth FC")),
		str(starter_club.get("league", "Nusantara Youth League")),
		int(starter_club.get("weekly_wage", 150))
	]

	_name_input.text_changed.connect(_on_form_changed)
	_age_spin.value_changed.connect(_on_age_changed)
	_nationality_input.text_changed.connect(_on_form_changed)
	_position_option.item_selected.connect(_on_option_selected)
	_foot_option.item_selected.connect(_on_option_selected)
	_random_name_btn.pressed.connect(_on_random_name_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_start_button.pressed.connect(_on_start_pressed)

	_refresh_preview()


func _populate_options() -> void:
	_position_option.clear()
	for pos in PlayerData.POSITIONS:
		_position_option.add_item(pos)
	_position_option.select(0)

	_foot_option.clear()
	for foot in PlayerData.PREFERRED_FEET:
		_foot_option.add_item(foot)
	_foot_option.select(0)


func _build_attribute_preview_grid() -> void:
	for child in _attr_grid.get_children():
		child.queue_free()
	_attribute_bars.clear()

	for group_name in PlayerData.ATTRIBUTE_GROUPS.keys():
		var group_box := VBoxContainer.new()
		group_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		group_box.add_theme_constant_override("separation", 4)

		var header := Label.new()
		header.text = String(group_name).to_upper()
		header.add_theme_color_override("font_color", Color(0.98, 0.82, 0.26))
		header.add_theme_font_size_override("font_size", 14)
		group_box.add_child(header)

		var keys: Array = PlayerData.ATTRIBUTE_GROUPS[group_name]
		for attr_key in keys:
			var bar_instance: AttributeBar = ATTRIBUTE_BAR_SCENE.instantiate() as AttributeBar
			group_box.add_child(bar_instance)
			_attribute_bars[String(attr_key)] = bar_instance

		_attr_grid.add_child(group_box)


func _get_selected_position() -> String:
	var idx: int = clampi(_position_option.selected, 0, PlayerData.POSITIONS.size() - 1)
	return PlayerData.POSITIONS[idx]


func _get_selected_foot() -> String:
	var idx: int = clampi(_foot_option.selected, 0, PlayerData.PREFERRED_FEET.size() - 1)
	return PlayerData.PREFERRED_FEET[idx]


func _refresh_preview() -> void:
	var p_name: String = _name_input.text.strip_edges()
	var p_age: int = int(_age_spin.value)
	var p_nat: String = _nationality_input.text.strip_edges()
	var p_pos: String = _get_selected_position()
	var p_foot: String = _get_selected_foot()

	_preview_player = PlayerData.create_new(
		p_name if not p_name.is_empty() else "Unnamed Prospect",
		p_age,
		p_nat if not p_nat.is_empty() else "Indonesia",
		p_pos,
		p_foot
	)

	_preview_sprite.texture = GK_SPRITE if p_pos == "GK" else USER_SPRITE
	_preview_name_label.text = _preview_player.player_name
	_preview_meta_label.text = "%s • Age %d • %s • %s Foot" % [
		_preview_player.position,
		_preview_player.age,
		_preview_player.nationality,
		_preview_player.preferred_foot
	]
	_ovr_value_label.text = str(_preview_player.calculate_overall())
	_role_desc_label.text = str(POSITION_ROLES.get(p_pos, ""))

	for attr_key in _attribute_bars.keys():
		var bar: AttributeBar = _attribute_bars[attr_key] as AttributeBar
		var label_text: String = str(PlayerData.ATTRIBUTE_LABELS.get(attr_key, attr_key))
		bar.set_attribute(label_text, _preview_player.get_attribute(String(attr_key)))


func _on_form_changed(_new_text: String) -> void:
	_error_label.text = ""
	_refresh_preview()


func _on_age_changed(_val: float) -> void:
	_refresh_preview()


func _on_option_selected(_idx: int) -> void:
	AudioManager.play_sfx("ui_click")
	_refresh_preview()


func _on_random_name_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_name_input.text = RANDOM_NAMES[randi() % RANDOM_NAMES.size()]
	_refresh_preview()


func _on_back_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	GameManager.go_to_main_menu()


func _on_start_pressed() -> void:
	var p_name: String = _name_input.text.strip_edges()
	if p_name.length() < 2:
		_error_label.text = "Please enter a player name (at least 2 characters)."
		return
	var p_nat: String = _nationality_input.text.strip_edges()
	if p_nat.is_empty():
		p_nat = "Indonesia"

	AudioManager.play_sfx("level_up")
	CareerManager.start_new_career(
		p_name,
		int(_age_spin.value),
		p_nat,
		_get_selected_position(),
		_get_selected_foot()
	)
	GameManager.go_to_career_dashboard()
