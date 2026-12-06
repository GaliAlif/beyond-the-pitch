extends Control

## Main Menu scene controller: New Career, Continue Career, Audio toggle, Quit.

@onready var _continue_button: Button = $CenterContainer/MenuPanel/VBox/ButtonBox/ContinueButton
@onready var _new_career_button: Button = $CenterContainer/MenuPanel/VBox/ButtonBox/NewCareerButton
@onready var _audio_button: Button = $CenterContainer/MenuPanel/VBox/ButtonBox/AudioButton
@onready var _quit_button: Button = $CenterContainer/MenuPanel/VBox/ButtonBox/QuitButton
@onready var _save_info_label: Label = $CenterContainer/MenuPanel/VBox/SaveInfoLabel
@onready var _status_label: Label = $CenterContainer/MenuPanel/VBox/StatusLabel


func _ready() -> void:
	_continue_button.pressed.connect(_on_continue_pressed)
	_new_career_button.pressed.connect(_on_new_career_pressed)
	_audio_button.pressed.connect(_on_audio_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)

	if OS.has_feature("web"):
		_quit_button.visible = false

	_refresh_save_state()
	_refresh_audio_label()
	AudioManager.play_bgm("menu")


func _refresh_save_state() -> void:
	var summary: Dictionary = SaveManager.get_save_summary()
	if bool(summary.get("exists", false)):
		_continue_button.disabled = false
		var club: Dictionary = CareerManager.get_club_by_id(str(summary.get("club_id", "")))
		_save_info_label.text = "SAVED CAREER: %s (%s | OVR %d | %s | S%d W%d)" % [
			str(summary.get("player_name", "Player")),
			str(summary.get("position", "ST")),
			int(summary.get("overall", 55)),
			str(club.get("short_name", "GYF")),
			int(summary.get("season", 1)),
			int(summary.get("week", 1))
		]
	else:
		_continue_button.disabled = true
		_save_info_label.text = "No saved career found. Start your journey!"


func _refresh_audio_label() -> void:
	_audio_button.text = "AUDIO: OFF" if AudioManager.is_muted else "AUDIO: ON"


func _on_continue_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	var result: Dictionary = CareerManager.load_saved_career()
	if bool(result.get("ok", false)):
		GameManager.go_to_career_dashboard()
	else:
		_status_label.text = "Load failed: %s" % str(result.get("error", "Unknown error."))
		_refresh_save_state()


func _on_new_career_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	GameManager.go_to_character_creation()


func _on_audio_pressed() -> void:
	AudioManager.toggle_mute()
	_refresh_audio_label()
	if not AudioManager.is_muted:
		AudioManager.play_sfx("ui_click")


func _on_quit_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	get_tree().quit()
