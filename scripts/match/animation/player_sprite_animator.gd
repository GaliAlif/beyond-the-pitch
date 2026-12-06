class_name PlayerSpriteAnimator
extends RefCounted

## Phase 9 Shared 16-Bit Sprite Sheet Binding & Frame Presenter.
## Loads each shared 384x128 sprite sheet ONCE into a static cache so all 22
## players share 4 lightweight textures with zero duplicate texture allocations.

const SHEET_HFRAMES: int = 12
const SHEET_VFRAMES: int = 4

const SHEET_PATHS: Dictionary = {
	"user": "res://assets/sprites/sheets/sheet_user.png",
	"home": "res://assets/sprites/sheets/sheet_home.png",
	"away": "res://assets/sprites/sheets/sheet_away.png",
	"gk": "res://assets/sprites/sheets/sheet_gk.png",
	"referee": "res://assets/sprites/sheets/sheet_referee.png",
}

const FALLBACK_PATHS: Dictionary = {
	"user": "res://assets/sprites/player_user.png",
	"home": "res://assets/sprites/player_home.png",
	"away": "res://assets/sprites/player_away.png",
	"gk": "res://assets/sprites/player_gk.png",
}

static var _shared_sheets: Dictionary = {} # role_key -> Texture2D


static func get_shared_sheet(role_key: String) -> Texture2D:
	if _shared_sheets.has(role_key):
		var cached: Texture2D = _shared_sheets[role_key] as Texture2D
		if cached != null:
			return cached
	var path: String = str(SHEET_PATHS.get(role_key, ""))
	var tex: Texture2D = null
	if not path.is_empty() and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null:
		var fb: String = str(FALLBACK_PATHS.get(role_key, ""))
		if not fb.is_empty() and ResourceLoader.exists(fb):
			tex = load(fb) as Texture2D
	if tex != null:
		_shared_sheets[role_key] = tex
	return tex


static func get_cached_texture_count() -> int:
	return _shared_sheets.size()


static func clear_cache() -> void:
	_shared_sheets.clear()


static func resolve_role_key(is_goalkeeper: bool, is_career_pro: bool, team_id: int) -> String:
	if is_goalkeeper:
		return "gk"
	if is_career_pro:
		return "user"
	return "home" if team_id == 0 else "away"


static func bind_sprite(sprite: Sprite2D, is_goalkeeper: bool, is_career_pro: bool, team_id: int) -> String:
	if sprite == null:
		return ""
	var role_key: String = resolve_role_key(is_goalkeeper, is_career_pro, team_id)
	var tex: Texture2D = get_shared_sheet(role_key)
	if tex != null:
		sprite.texture = tex
		var is_sheet: bool = tex.get_width() >= 384 and tex.get_height() >= 128
		sprite.hframes = SHEET_HFRAMES if is_sheet else 1
		sprite.vframes = SHEET_VFRAMES if is_sheet else 1
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return role_key


static func apply_controller_to_sprite(
	sprite: Sprite2D,
	base_sprite_pos: Vector2,
	anim_ctrl: PlayerAnimationController
) -> void:
	if sprite == null or anim_ctrl == null:
		return
	var max_frames: int = maxi(1, sprite.hframes * sprite.vframes)
	var next_frame: int = clampi(anim_ctrl.current_frame, 0, max_frames - 1)
	if sprite.frame != next_frame:
		sprite.frame = next_frame
	if sprite.flip_h != anim_ctrl.facing_flip_h:
		sprite.flip_h = anim_ctrl.facing_flip_h
	var next_pos: Vector2 = base_sprite_pos + anim_ctrl.visual_offset
	if sprite.position.distance_squared_to(next_pos) > 0.0004:
		sprite.position = next_pos
	if absf(sprite.rotation - anim_ctrl.visual_rotation) > 0.0005:
		sprite.rotation = anim_ctrl.visual_rotation
	if sprite.scale.distance_squared_to(anim_ctrl.visual_scale) > 0.0001:
		sprite.scale = anim_ctrl.visual_scale
