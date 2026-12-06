class_name PitchRenderer
extends Node2D

## Renders the 16-bit pixel-art football stadium & pitch directly from PitchGeometry,
## guaranteeing exact alignment between visual markings and authoritative match bounds.

const COLOR_STADIUM_BG: Color = Color(0.094, 0.141, 0.208, 1.0)
const COLOR_APRON: Color = Color(0.106, 0.412, 0.196, 1.0)
const COLOR_TURF_LIGHT: Color = Color(0.180, 0.620, 0.298, 1.0)
const COLOR_TURF_DARK: Color = Color(0.149, 0.541, 0.259, 1.0)
const COLOR_LINE: Color = Color(0.933, 0.973, 0.941, 0.94)
const COLOR_NET_BG: Color = Color(0.86, 0.91, 0.95, 0.42)
const COLOR_NET_MESH: Color = Color(0.94, 0.97, 1.0, 0.78)
const COLOR_AD_BOARD: Color = Color(0.125, 0.188, 0.290, 1.0)
const COLOR_AD_ACCENT: Color = Color(0.976, 0.824, 0.259, 0.85)

const STRIPE_COUNT: int = 16
const LINE_WIDTH: float = 4.0

static var _top_stand_tex: ImageTexture = null
static var _bot_stand_tex: ImageTexture = null


func _ready() -> void:
	z_index = -10
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_stand_textures()
	queue_redraw()


func _draw() -> void:
	var wr: Rect2 = PitchGeometry.WORLD_RECT
	var pr: Rect2 = PitchGeometry.PITCH_RECT
	var mid: Vector2 = PitchGeometry.CENTER_SPOT

	# Outer stadium terrace background
	draw_rect(wr, COLOR_STADIUM_BG, true)

	# Retro pixel crowd along top and bottom stands
	_draw_pixel_stands(wr, pr)

	# Grass apron around playable pitch
	var apron: Rect2 = pr.grow_individual(76.0, 56.0, 76.0, 56.0)
	draw_rect(apron, COLOR_APRON, true)

	# Subtle perimeter advertising boards (top & bottom touchlines)
	draw_rect(Rect2(pr.position.x, pr.position.y - 36.0, pr.size.x, 12.0), COLOR_AD_BOARD, true)
	draw_rect(Rect2(pr.position.x, pr.position.y - 36.0, pr.size.x, 3.0), COLOR_AD_ACCENT, true)
	draw_rect(Rect2(pr.position.x, pr.end.y + 24.0, pr.size.x, 12.0), COLOR_AD_BOARD, true)
	draw_rect(Rect2(pr.position.x, pr.end.y + 33.0, pr.size.x, 3.0), COLOR_AD_ACCENT, true)

	# Mowed turf stripes
	var stripe_w: float = pr.size.x / float(STRIPE_COUNT)
	for i in range(STRIPE_COUNT):
		var sx: float = pr.position.x + float(i) * stripe_w
		var col: Color = COLOR_TURF_LIGHT if i % 2 == 0 else COLOR_TURF_DARK
		draw_rect(Rect2(sx, pr.position.y, stripe_w + 1.0, pr.size.y), col, true)

	# Outer touchlines & goal lines
	draw_rect(pr, COLOR_LINE, false, LINE_WIDTH)

	# Halfway line & center circle
	draw_line(Vector2(mid.x, pr.position.y), Vector2(mid.x, pr.end.y), COLOR_LINE, LINE_WIDTH)
	draw_arc(mid, PitchGeometry.CENTER_CIRCLE_RADIUS, 0.0, TAU, 48, COLOR_LINE, LINE_WIDTH)
	draw_rect(Rect2(mid - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), COLOR_LINE, true)

	# Penalty areas & goal areas (6-yard boxes)
	draw_rect(PitchGeometry.LEFT_PENALTY_RECT, COLOR_LINE, false, LINE_WIDTH)
	draw_rect(PitchGeometry.RIGHT_PENALTY_RECT, COLOR_LINE, false, LINE_WIDTH)
	draw_rect(PitchGeometry.LEFT_GOAL_AREA_RECT, COLOR_LINE, false, LINE_WIDTH)
	draw_rect(PitchGeometry.RIGHT_GOAL_AREA_RECT, COLOR_LINE, false, LINE_WIDTH)

	# Penalty spots & penalty arcs ("D")
	draw_rect(Rect2(PitchGeometry.LEFT_PENALTY_SPOT - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), COLOR_LINE, true)
	draw_rect(Rect2(PitchGeometry.RIGHT_PENALTY_SPOT - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), COLOR_LINE, true)
	draw_arc(PitchGeometry.LEFT_PENALTY_SPOT, 148.0, -0.62, 0.62, 20, COLOR_LINE, LINE_WIDTH)
	draw_arc(PitchGeometry.RIGHT_PENALTY_SPOT, 148.0, PI - 0.62, PI + 0.62, 20, COLOR_LINE, LINE_WIDTH)

	# Corner arcs
	var cr: float = PitchGeometry.CORNER_ARC_RADIUS
	draw_arc(PitchGeometry.CORNER_TOP_LEFT, cr, 0.0, PI * 0.5, 10, COLOR_LINE, LINE_WIDTH)
	draw_arc(PitchGeometry.CORNER_TOP_RIGHT, cr, PI * 0.5, PI, 10, COLOR_LINE, LINE_WIDTH)
	draw_arc(PitchGeometry.CORNER_BOTTOM_RIGHT, cr, PI, PI * 1.5, 10, COLOR_LINE, LINE_WIDTH)
	draw_arc(PitchGeometry.CORNER_BOTTOM_LEFT, cr, PI * 1.5, TAU, 10, COLOR_LINE, LINE_WIDTH)

	# Left & Right Goal Nets + Posts
	_draw_goal_net(PitchGeometry.LEFT_GOAL_NET_RECT, true)
	_draw_goal_net(PitchGeometry.RIGHT_GOAL_NET_RECT, false)


func _draw_goal_net(net_rect: Rect2, is_left: bool) -> void:
	draw_rect(net_rect, COLOR_NET_BG, true)
	var step_x: float = 10.0
	var step_y: float = 12.0
	var x: float = net_rect.position.x + step_x
	while x < net_rect.end.x:
		draw_line(Vector2(x, net_rect.position.y), Vector2(x, net_rect.end.y), COLOR_NET_MESH, 1.5)
		x += step_x
	var y: float = net_rect.position.y + step_y
	while y < net_rect.end.y:
		draw_line(Vector2(net_rect.position.x, y), Vector2(net_rect.end.x, y), COLOR_NET_MESH, 1.5)
		y += step_y
	draw_rect(net_rect, Color.WHITE, false, 4.0)

	# Goalpost caps on goal line
	var post_x: float = net_rect.end.x if is_left else net_rect.position.x
	draw_circle(Vector2(post_x, net_rect.position.y), 5.0, Color.WHITE)
	draw_circle(Vector2(post_x, net_rect.end.y), 5.0, Color.WHITE)


func _ensure_stand_textures() -> void:
	if _top_stand_tex != null and _bot_stand_tex != null:
		return
	var wr: Rect2 = PitchGeometry.WORLD_RECT
	var pr: Rect2 = PitchGeometry.PITCH_RECT
	var crowd_palette: Array[Color] = [
		Color(0.84, 0.16, 0.16, 0.9),
		Color(0.97, 0.98, 0.99, 0.9),
		Color(0.98, 0.82, 0.26, 0.9),
		Color(0.22, 0.74, 0.97, 0.9),
		Color(0.58, 0.64, 0.72, 0.85)
	]
	# Half-res 2px-per-texel crisp pixel-art strips (replaces ~840 draw_rect primitives with 2 quads!)
	var x_start: float = pr.position.x - 40.0
	var x_end: float = pr.end.x + 40.0
	var tex_w: int = int(ceil((x_end - x_start) * 0.5))
	var tex_h: int = 24 # covers 48 world px vertically at 2px/texel

	var top_img: Image = Image.create(tex_w, tex_h, false, Image.FORMAT_RGBA8)
	top_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for row_y in [14.0, 28.0, 42.0]:
		var x: float = x_start
		var idx: int = int(row_y)
		var py: int = int((row_y - 10.0) * 0.5)
		while x < x_end:
			var px: int = int((x - x_start) * 0.5)
			var col: Color = crowd_palette[idx % crowd_palette.size()]
			top_img.fill_rect(Rect2i(px, py, 3, 3), col)
			x += 16.0
			idx += 3
	_top_stand_tex = ImageTexture.create_from_image(top_img)

	var bot_img: Image = Image.create(tex_w, tex_h, false, Image.FORMAT_RGBA8)
	bot_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var bot_base_y: float = wr.end.y - 50.0
	for row_y in [wr.end.y - 46.0, wr.end.y - 32.0, wr.end.y - 18.0]:
		var x2: float = x_start
		var idx2: int = int(row_y) + 2
		var py2: int = int((row_y - bot_base_y) * 0.5)
		while x2 < x_end:
			var px2: int = int((x2 - x_start) * 0.5)
			var col2: Color = crowd_palette[idx2 % crowd_palette.size()]
			bot_img.fill_rect(Rect2i(px2, py2, 3, 3), col2)
			x2 += 16.0
			idx2 += 5
	_bot_stand_tex = ImageTexture.create_from_image(bot_img)


func _draw_pixel_stands(wr: Rect2, pr: Rect2) -> void:
	_ensure_stand_textures()
	var x_start: float = pr.position.x - 40.0
	var strip_w: float = (pr.end.x + 40.0) - x_start
	if _top_stand_tex != null:
		draw_texture_rect(_top_stand_tex, Rect2(x_start, 10.0, strip_w, 48.0), false)
	if _bot_stand_tex != null:
		draw_texture_rect(_bot_stand_tex, Rect2(x_start, wr.end.y - 50.0, strip_w, 48.0), false)
