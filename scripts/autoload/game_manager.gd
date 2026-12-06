extends Node

## Autoload GameManager: Coordinates high-level game state, centralized input
## verification, and safe scene navigation.

enum GameState {
	MAIN_MENU,
	CHARACTER_CREATION,
	CAREER_DASHBOARD,
	MATCH,
	MATCH_SUMMARY
}

signal state_changed(new_state: int)
signal scene_change_failed(path: String, error_code: int)

const SCENE_MAIN_MENU: String = "res://scenes/main/main_menu.tscn"
const SCENE_CHARACTER_CREATION: String = "res://scenes/character/character_creation.tscn"
const SCENE_CAREER_DASHBOARD: String = "res://scenes/career/career_dashboard.tscn"
const SCENE_MATCH: String = "res://scenes/match/football_match.tscn"
const SCENE_MATCH_SUMMARY: String = "res://scenes/match/match_summary.tscn"

var current_state: GameState = GameState.MAIN_MENU


func _ready() -> void:
	_ensure_input_actions()


func _ensure_input_actions() -> void:
	var action_keys: Dictionary = {
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"action_shoot": [KEY_SPACE],
		"action_pass": [KEY_J],
		"action_sprint": [KEY_K],
		"action_tackle": [KEY_L],
		"ui_pause": [KEY_ESCAPE]
	}

	for action_name in action_keys.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		if InputMap.action_get_events(action_name).is_empty():
			for keycode in action_keys[action_name]:
				var ev := InputEventKey.new()
				ev.physical_keycode = int(keycode)
				InputMap.action_add_event(action_name, ev)


func _change_scene(scene_path: String, target_state: GameState) -> bool:
	if not ResourceLoader.exists(scene_path):
		push_error("GameManager: Scene does not exist: %s" % scene_path)
		scene_change_failed.emit(scene_path, ERR_FILE_NOT_FOUND)
		return false

	get_tree().paused = false
	var err: int = get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_error("GameManager: Failed to change scene to %s (err %d)" % [scene_path, err])
		scene_change_failed.emit(scene_path, err)
		return false

	current_state = target_state
	state_changed.emit(int(current_state))
	return true


func go_to_main_menu() -> bool:
	return _change_scene(SCENE_MAIN_MENU, GameState.MAIN_MENU)


func go_to_character_creation() -> bool:
	return _change_scene(SCENE_CHARACTER_CREATION, GameState.CHARACTER_CREATION)


func go_to_career_dashboard() -> bool:
	if not CareerManager.has_active_career():
		return go_to_main_menu()
	return _change_scene(SCENE_CAREER_DASHBOARD, GameState.CAREER_DASHBOARD)


func go_to_match() -> bool:
	if not CareerManager.has_active_career():
		return go_to_main_menu()
	AudioManager.stop_bgm()
	return _change_scene(SCENE_MATCH, GameState.MATCH)


func go_to_match_summary() -> bool:
	return _change_scene(SCENE_MATCH_SUMMARY, GameState.MATCH_SUMMARY)
