class_name SquadManagementView
extends VBoxContainer

## Phase 12 Squad Management & Club Finances UI panel (on-demand refresh only).
## Shows complete squad overview, starting XI vs substitutes, position depth/shortages,
## club finances, squad role assignment, youth promotion, and transfer listing.

const FILTER_TABS: Array[String] = ["ALL", "XI", "SUBS", "GK", "DEF", "MID", "FWD"]

var _active_filter: String = "ALL"
var _selected_player_id: String = ""
var _built: bool = false

var _finance_label: Label
var _kpi_label: Label
var _filter_buttons: Dictionary = {}
var _list_vbox: VBoxContainer

# Right Inspector
var _detail_title: Label
var _detail_meta: Label
var _role_opt: OptionButton
var _apply_role_btn: Button
var _promote_btn: Button
var _list_toggle_btn: Button
var _feedback_label: Label


func _ready() -> void:
	_ensure_ui_built()


func _ensure_ui_built() -> void:
	if _built:
		return
	_built = true
	add_theme_constant_override("separation", 8)

	# 1. Header Row
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 10)
	add_child(header_row)

	var title := Label.new()
	title.text = "SQUAD MANAGEMENT & CLUB FINANCES"
	title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.26))
	title.add_theme_font_size_override("font_size", 19)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(title)

	_finance_label = Label.new()
	_finance_label.text = "BUDGET: $0 | WAGE: $0/$0"
	_finance_label.add_theme_color_override("font_color", Color(0.42, 0.94, 0.63))
	_finance_label.add_theme_font_size_override("font_size", 13)
	header_row.add_child(_finance_label)

	# 2. KPI Summary Panel
	var kpi_panel := PanelContainer.new()
	add_child(kpi_panel)

	_kpi_label = Label.new()
	_kpi_label.text = "SQUAD: 0 | XI OVR: 0.0 | AVG AGE: 0.0"
	_kpi_label.add_theme_color_override("font_color", Color(0.84, 0.92, 0.98))
	_kpi_label.add_theme_font_size_override("font_size", 12)
	_kpi_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kpi_panel.add_child(_kpi_label)

	# 3. Position / Lineup Filter Tabs
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 6)
	add_child(filter_row)

	for key in FILTER_TABS:
		var b := Button.new()
		b.name = "SquadFilter_%s" % key
		b.text = key
		b.custom_minimum_size = Vector2(68, 28)
		b.pressed.connect(_set_filter.bind(key))
		filter_row.add_child(b)
		_filter_buttons[key] = b

	# 4. Main Split
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 10)
	add_child(split)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.4
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.name = "SquadList"
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_vbox)

	# Right Management Inspector
	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(340, 0)
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.0
	split.add_child(right_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	right_panel.add_child(vbox)

	_detail_title = Label.new()
	_detail_title.text = "SELECT A SQUAD PLAYER"
	_detail_title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.26))
	_detail_title.add_theme_font_size_override("font_size", 16)
	vbox.add_child(_detail_title)

	_detail_meta = Label.new()
	_detail_meta.text = "Inspect squad depth, assign roles, promote youth, or update transfer status."
	_detail_meta.add_theme_color_override("font_color", Color(0.84, 0.91, 0.98))
	_detail_meta.add_theme_font_size_override("font_size", 12)
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_detail_meta)

	vbox.add_child(HSeparator.new())

	var role_title := Label.new()
	role_title.text = "ASSIGN SQUAD ROLE"
	role_title.add_theme_color_override("font_color", Color(0.45, 0.77, 0.99))
	role_title.add_theme_font_size_override("font_size", 13)
	vbox.add_child(role_title)

	var role_row := HBoxContainer.new()
	role_row.add_theme_constant_override("separation", 6)
	vbox.add_child(role_row)

	_role_opt = OptionButton.new()
	_role_opt.name = "SquadRoleOpt"
	_role_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for r in range(6):
		_role_opt.add_item(TransferPlayerListing.get_role_label(r))
	role_row.add_child(_role_opt)

	_apply_role_btn = Button.new()
	_apply_role_btn.name = "ApplyRoleBtn"
	_apply_role_btn.text = "APPLY"
	_apply_role_btn.custom_minimum_size = Vector2(84, 30)
	_apply_role_btn.pressed.connect(_on_apply_role_pressed)
	role_row.add_child(_apply_role_btn)

	_promote_btn = Button.new()
	_promote_btn.name = "PromoteYouthBtn"
	_promote_btn.text = "PROMOTE YOUTH TO FIRST TEAM"
	_promote_btn.custom_minimum_size = Vector2(0, 34)
	_promote_btn.pressed.connect(_on_promote_youth_pressed)
	vbox.add_child(_promote_btn)

	_list_toggle_btn = Button.new()
	_list_toggle_btn.name = "ToggleTransferListBtn"
	_list_toggle_btn.text = "ADD TO TRANSFER LIST"
	_list_toggle_btn.custom_minimum_size = Vector2(0, 34)
	_list_toggle_btn.pressed.connect(_on_toggle_transfer_list_pressed)
	vbox.add_child(_list_toggle_btn)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	_feedback_label = Label.new()
	_feedback_label.name = "SquadFeedbackLabel"
	_feedback_label.text = ""
	_feedback_label.add_theme_font_size_override("font_size", 12)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_feedback_label)


func refresh() -> void:
	_ensure_ui_built()
	if not CareerManager.has_active_career():
		return

	var ov: Dictionary = CareerManager.get_squad_overview()
	if ov.is_empty():
		return

	_finance_label.text = "TRANSFER BUDGET: $%d  |  WAGE: $%d / $%d/wk  |  REP: %d" % [
		int(ov["transfer_budget"]),
		int(ov["weekly_wage_bill"]),
		int(ov["wage_budget"]),
		int(ov["reputation"])
	]

	var depth: Dictionary = ov["depth"] as Dictionary
	var shortages: Array = ov["shortages"] as Array
	var short_str: String = "NONE" if shortages.is_empty() else ", ".join(PackedStringArray(shortages))
	_kpi_label.text = (
		"%s  |  SQUAD: %d (%d AVAIL)  |  XI OVR: %.1f  |  SQUAD OVR: %.1f  |  AVG AGE: %.1f  |  EXPIRING: %d\n"
		+ "DEPTH: GK %d/%d • DEF %d/%d • MID %d/%d • FWD %d/%d   |   SHORTAGES: %s"
	) % [
		str(ov["club_name"]), int(ov["squad_size"]), int(ov["available_count"]),
		float(ov["starting_xi_rating"]), float(ov["squad_rating"]), float(ov["average_age"]),
		int(ov["expiring_contracts"]),
		int(depth["GK"]["count"]), int(depth["GK"]["recommended"]),
		int(depth["DEF"]["count"]), int(depth["DEF"]["recommended"]),
		int(depth["MID"]["count"]), int(depth["MID"]["recommended"]),
		int(depth["FWD"]["count"]), int(depth["FWD"]["recommended"]),
		short_str
	]

	for k in _filter_buttons.keys():
		(_filter_buttons[k] as Button).disabled = (String(k) == _active_filter)

	var starters_set: Dictionary = {}
	for s in (ov["starters"] as Array):
		starters_set[(s as TransferPlayerListing).player_id] = true

	var shown_players: Array = []
	match _active_filter:
		"XI": shown_players = ov["starters"] as Array
		"SUBS": shown_players = ov["substitutes"] as Array
		"GK", "DEF", "MID", "FWD": shown_players = (ov["groups"] as Dictionary).get(_active_filter, []) as Array
		_: shown_players = ov["players"] as Array

	for child in _list_vbox.get_children():
		child.queue_free()

	if shown_players.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No players in this squad group."
		_list_vbox.add_child(empty_lbl)
		_selected_player_id = ""
		_refresh_detail()
		return

	var found: bool = false
	for item in shown_players:
		var p: TransferPlayerListing = item as TransferPlayerListing
		if p == null:
			continue
		if p.player_id == _selected_player_id:
			found = true
		var xi_tag: String = "XI " if starters_set.has(p.player_id) else "SUB"
		var extra: String = ""
		if p.is_career_pro:
			extra += " [PRO]"
		if p.is_youth:
			extra += " [YTH]"
		if p.transfer_listed:
			extra += " [LIST]"
		var c: ContractData = CareerManager.management_repo.get_active_contract(p.player_id)
		var wage_s: int = c.weekly_wage if c != null else 0

		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 32)
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.add_theme_font_size_override("font_size", 12)
		row_btn.text = "#%2d [%s] %-17s | %-3s | A:%2d | OVR:%2d | %-10s | $%4d%s" % [
			p.shirt_number, xi_tag, p.get_name().substr(0, 17), p.get_position(),
			p.get_age(), p.get_overall(),
			TransferPlayerListing.get_role_label(p.squad_role).substr(0, 10),
			wage_s, extra
		]
		if p.player_id == _selected_player_id:
			row_btn.modulate = Color(1.0, 0.92, 0.55)
		elif p.is_career_pro:
			row_btn.modulate = Color(0.65, 0.95, 1.0)
		row_btn.pressed.connect(_on_player_selected.bind(p.player_id))
		_list_vbox.add_child(row_btn)

	if not found:
		_selected_player_id = (shown_players[0] as TransferPlayerListing).player_id
	_refresh_detail()


func _refresh_detail() -> void:
	if _selected_player_id.is_empty():
		_detail_title.text = "NO PLAYER SELECTED"
		_detail_meta.text = "Select a squad member to manage role, youth status, or transfer listing."
		_apply_role_btn.disabled = true
		_promote_btn.disabled = true
		_list_toggle_btn.disabled = true
		return

	var prof: Dictionary = CareerManager.get_market_player_profile(_selected_player_id)
	if prof.is_empty():
		return

	_detail_title.text = "#%d %s (%s) — OVR %d / POT %d" % [
		int(prof["shirt_number"]), str(prof["player_name"]),
		str(prof["position"]), int(prof["overall"]), int(prof["potential"])
	]
	_detail_meta.text = (
		"Age %d • %s • Foot: %s\n"
		+ "Role: %s  |  Youth: %s  |  Transfer Listed: %s\n"
		+ "Value: $%d  |  Wage: $%d/wk  |  Expires: %s (%dw)"
	) % [
		int(prof["age"]), str(prof["nationality"]), str(prof["preferred_foot"]),
		str(prof["squad_role_label"]),
		"Yes" if bool(prof["is_youth"]) else "No",
		"Yes" if bool(prof["transfer_listed"]) else "No",
		int(prof["market_value"]), int(prof["weekly_wage"]),
		str(prof["expiration_label"]), int(prof["remaining_weeks"])
	]

	_role_opt.selected = clampi(int(prof["squad_role"]), 0, 5)
	_apply_role_btn.disabled = false
	var is_youth: bool = bool(prof["is_youth"]) or int(prof["squad_role"]) == TransferPlayerListing.SquadRole.YOUTH_PROSPECT
	_promote_btn.disabled = not is_youth
	var is_listed: bool = bool(prof["transfer_listed"])
	_list_toggle_btn.disabled = false
	_list_toggle_btn.text = "REMOVE FROM TRANSFER LIST" if is_listed else "ADD TO TRANSFER LIST"


func _set_filter(tab_key: String) -> void:
	AudioManager.play_sfx("ui_click")
	_active_filter = tab_key
	refresh()


func _on_player_selected(player_id: String) -> void:
	AudioManager.play_sfx("ui_click")
	_selected_player_id = player_id
	_feedback_label.text = ""
	refresh()


func _on_apply_role_pressed() -> void:
	if _selected_player_id.is_empty():
		return
	var res: Dictionary = CareerManager.assign_player_squad_role(_selected_player_id, _role_opt.selected)
	if bool(res.get("ok", false)):
		_feedback_label.text = "Role updated to %s." % str(res.get("role_label", ""))
		_feedback_label.add_theme_color_override("font_color", Color(0.35, 0.94, 0.60))
		refresh()
	else:
		_feedback_label.text = "ERROR: %s" % str(res.get("error", ""))
		_feedback_label.add_theme_color_override("font_color", Color(0.98, 0.48, 0.48))


func _on_promote_youth_pressed() -> void:
	if _selected_player_id.is_empty():
		return
	var res: Dictionary = CareerManager.promote_squad_youth(_selected_player_id)
	if bool(res.get("ok", false)):
		_feedback_label.text = str(res.get("message", "Promoted to First Team!"))
		_feedback_label.add_theme_color_override("font_color", Color(0.35, 0.94, 0.60))
		refresh()
	else:
		_feedback_label.text = "ERROR: %s" % str(res.get("error", ""))
		_feedback_label.add_theme_color_override("font_color", Color(0.98, 0.48, 0.48))


func _on_toggle_transfer_list_pressed() -> void:
	if _selected_player_id.is_empty():
		return
	var p: TransferPlayerListing = CareerManager.management_repo.get_player(_selected_player_id)
	if p == null:
		return
	var res: Dictionary = CareerManager.toggle_player_transfer_list(_selected_player_id, not p.transfer_listed)
	if bool(res.get("ok", false)):
		_feedback_label.text = str(res.get("message", "Transfer status updated."))
		_feedback_label.add_theme_color_override("font_color", Color(0.45, 0.92, 0.68))
		refresh()
	else:
		_feedback_label.text = "ERROR: %s" % str(res.get("error", ""))
		_feedback_label.add_theme_color_override("font_color", Color(0.98, 0.48, 0.48))
