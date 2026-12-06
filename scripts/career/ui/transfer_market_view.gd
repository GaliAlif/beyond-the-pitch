class_name TransferMarketView
extends VBoxContainer

## Phase 12 Transfer Market UI panel (on-demand refresh only; zero per-frame polling).
## Supports search, position/OVR/value/listed filters, deterministic sorting,
## full player profile inspection, and live transfer offer submission.

signal offer_submitted(transfer_id: String)
signal open_negotiations_requested(transfer_id: String)

const MAX_DISPLAY_ROWS: int = 48
const POSITION_OPTIONS: Array[String] = ["ALL", "GK", "DEF", "MID", "FWD", "ST", "LW", "RW", "CAM", "CM", "CDM", "CB", "LB", "RB"]
const OVR_THRESHOLDS: Array[int] = [1, 55, 60, 65, 70]
const VALUE_LIMITS: Array[int] = [999999999, 5000, 10000, 20000, 50000]
const SORT_KEYS: Array[String] = ["rating", "value", "potential", "age"]

var _filter: TransferMarketFilter = TransferMarketFilter.new()
var _selected_player_id: String = ""
var _last_offer_id: String = ""
var _built: bool = false

# Header & Filter Controls
var _budget_label: Label
var _search_edit: LineEdit
var _pos_opt: OptionButton
var _ovr_opt: OptionButton
var _val_opt: OptionButton
var _sort_opt: OptionButton
var _listed_check: CheckBox
var _count_label: Label
var _list_vbox: VBoxContainer

# Detail & Offer Controls
var _detail_title: Label
var _detail_meta: Label
var _detail_contract: Label
var _detail_attrs: Label
var _offer_spin: SpinBox
var _submit_btn: Button
var _goto_neg_btn: Button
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
	header_row.add_theme_constant_override("separation", 12)
	add_child(header_row)

	var title := Label.new()
	title.text = "TRANSFER MARKET"
	title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.26))
	title.add_theme_font_size_override("font_size", 19)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(title)

	_budget_label = Label.new()
	_budget_label.text = "TRANSFER BUDGET: $0 | WAGE ROOM: $0/wk"
	_budget_label.add_theme_color_override("font_color", Color(0.42, 0.94, 0.63))
	_budget_label.add_theme_font_size_override("font_size", 13)
	header_row.add_child(_budget_label)

	# 2. Filter Bar
	var filter_panel := PanelContainer.new()
	add_child(filter_panel)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 6)
	filter_panel.add_child(filter_row)

	_search_edit = LineEdit.new()
	_search_edit.name = "SearchInput"
	_search_edit.placeholder_text = "Search player..."
	_search_edit.custom_minimum_size = Vector2(150, 30)
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.text_changed.connect(_on_filter_changed)
	filter_row.add_child(_search_edit)

	_pos_opt = OptionButton.new()
	_pos_opt.name = "PositionFilter"
	_pos_opt.custom_minimum_size = Vector2(78, 30)
	for pos_str in POSITION_OPTIONS:
		_pos_opt.add_item(pos_str)
	_pos_opt.item_selected.connect(_on_filter_index_changed)
	filter_row.add_child(_pos_opt)

	_ovr_opt = OptionButton.new()
	_ovr_opt.name = "OvrFilter"
	_ovr_opt.custom_minimum_size = Vector2(96, 30)
	_ovr_opt.add_item("OVR: Any")
	_ovr_opt.add_item("OVR 55+")
	_ovr_opt.add_item("OVR 60+")
	_ovr_opt.add_item("OVR 65+")
	_ovr_opt.add_item("OVR 70+")
	_ovr_opt.item_selected.connect(_on_filter_index_changed)
	filter_row.add_child(_ovr_opt)

	_val_opt = OptionButton.new()
	_val_opt.name = "ValueFilter"
	_val_opt.custom_minimum_size = Vector2(110, 30)
	_val_opt.add_item("Value: Any")
	_val_opt.add_item("<= $5,000")
	_val_opt.add_item("<= $10,000")
	_val_opt.add_item("<= $20,000")
	_val_opt.add_item("<= $50,000")
	_val_opt.item_selected.connect(_on_filter_index_changed)
	filter_row.add_child(_val_opt)

	_sort_opt = OptionButton.new()
	_sort_opt.name = "SortSelect"
	_sort_opt.custom_minimum_size = Vector2(106, 30)
	_sort_opt.add_item("Sort: OVR")
	_sort_opt.add_item("Sort: Value")
	_sort_opt.add_item("Sort: Potential")
	_sort_opt.add_item("Sort: Age")
	_sort_opt.item_selected.connect(_on_filter_index_changed)
	filter_row.add_child(_sort_opt)

	_listed_check = CheckBox.new()
	_listed_check.name = "ListedCheck"
	_listed_check.text = "Listed"
	_listed_check.toggled.connect(_on_listed_toggled)
	filter_row.add_child(_listed_check)

	var reset_btn := Button.new()
	reset_btn.name = "ResetFilterBtn"
	reset_btn.text = "RESET"
	reset_btn.custom_minimum_size = Vector2(64, 30)
	reset_btn.pressed.connect(_on_reset_filters)
	filter_row.add_child(reset_btn)

	# 3. Main Split (Left Player List | Right Player Detail & Offer)
	var body_split := HBoxContainer.new()
	body_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_split.add_theme_constant_override("separation", 10)
	add_child(body_split)

	var left_box := VBoxContainer.new()
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_box.size_flags_stretch_ratio = 1.45
	left_box.add_theme_constant_override("separation", 4)
	body_split.add_child(left_box)

	_count_label = Label.new()
	_count_label.text = "PLAYERS FOUND: 0"
	_count_label.add_theme_color_override("font_color", Color(0.68, 0.84, 0.98))
	_count_label.add_theme_font_size_override("font_size", 12)
	left_box.add_child(_count_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_box.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.name = "MarketList"
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_vbox)

	# Right Detail Panel
	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(345, 0)
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.0
	body_split.add_child(right_panel)

	var detail_vbox := VBoxContainer.new()
	detail_vbox.add_theme_constant_override("separation", 6)
	right_panel.add_child(detail_vbox)

	_detail_title = Label.new()
	_detail_title.text = "SELECT A PLAYER"
	_detail_title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.26))
	_detail_title.add_theme_font_size_override("font_size", 16)
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_vbox.add_child(_detail_title)

	_detail_meta = Label.new()
	_detail_meta.text = "Browse or filter players on the left to inspect profile & make an offer."
	_detail_meta.add_theme_color_override("font_color", Color(0.84, 0.91, 0.98))
	_detail_meta.add_theme_font_size_override("font_size", 12)
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_vbox.add_child(_detail_meta)

	_detail_contract = Label.new()
	_detail_contract.text = ""
	_detail_contract.add_theme_color_override("font_color", Color(0.55, 0.92, 0.72))
	_detail_contract.add_theme_font_size_override("font_size", 12)
	_detail_contract.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_vbox.add_child(_detail_contract)

	var sep1 := HSeparator.new()
	detail_vbox.add_child(sep1)

	_detail_attrs = Label.new()
	_detail_attrs.text = ""
	_detail_attrs.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96))
	_detail_attrs.add_theme_font_size_override("font_size", 12)
	_detail_attrs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_vbox.add_child(_detail_attrs)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_vbox.add_child(spacer)

	var sep2 := HSeparator.new()
	detail_vbox.add_child(sep2)

	var offer_caption := Label.new()
	offer_caption.text = "PERMANENT TRANSFER BID"
	offer_caption.add_theme_color_override("font_color", Color(0.45, 0.77, 0.99))
	offer_caption.add_theme_font_size_override("font_size", 13)
	detail_vbox.add_child(offer_caption)

	var offer_row := HBoxContainer.new()
	offer_row.add_theme_constant_override("separation", 6)
	detail_vbox.add_child(offer_row)

	var fee_lbl := Label.new()
	fee_lbl.text = "Fee ($):"
	fee_lbl.add_theme_font_size_override("font_size", 12)
	offer_row.add_child(fee_lbl)

	_offer_spin = SpinBox.new()
	_offer_spin.name = "OfferFeeSpin"
	_offer_spin.min_value = 500
	_offer_spin.max_value = 500000
	_offer_spin.step = 250
	_offer_spin.value = 3000
	_offer_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	offer_row.add_child(_offer_spin)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	detail_vbox.add_child(btn_row)

	_submit_btn = Button.new()
	_submit_btn.name = "SubmitOfferBtn"
	_submit_btn.text = "SUBMIT OFFER"
	_submit_btn.custom_minimum_size = Vector2(0, 34)
	_submit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_submit_btn.pressed.connect(_on_submit_offer_pressed)
	btn_row.add_child(_submit_btn)

	_goto_neg_btn = Button.new()
	_goto_neg_btn.name = "OpenNegotiationsBtn"
	_goto_neg_btn.text = "NEGOTIATIONS ->"
	_goto_neg_btn.custom_minimum_size = Vector2(130, 34)
	_goto_neg_btn.visible = false
	_goto_neg_btn.pressed.connect(_on_open_negotiations_pressed)
	btn_row.add_child(_goto_neg_btn)

	_feedback_label = Label.new()
	_feedback_label.name = "MarketFeedbackLabel"
	_feedback_label.text = ""
	_feedback_label.add_theme_font_size_override("font_size", 12)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_vbox.add_child(_feedback_label)


func refresh() -> void:
	_ensure_ui_built()
	if not CareerManager.has_active_career():
		return

	var fin: Dictionary = CareerManager.get_current_club_finances()
	_budget_label.text = "BUDGET: $%d  |  WAGE ROOM: $%d/wk" % [
		int(fin.get("transfer_budget", 0)),
		int(fin.get("wage_remaining", 0))
	]

	_sync_filter_from_controls()
	var results: Array[TransferPlayerListing] = CareerManager.browse_transfer_market(_filter)
	var shown: int = mini(results.size(), MAX_DISPLAY_ROWS)
	_count_label.text = "MARKET PLAYERS: %d (showing %d)" % [results.size(), shown]

	for child in _list_vbox.get_children():
		child.queue_free()

	if results.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No players match the current filters."
		empty_lbl.add_theme_color_override("font_color", Color(0.7, 0.78, 0.88))
		_list_vbox.add_child(empty_lbl)
		_selected_player_id = ""
		_refresh_detail()
		return

	var found_selected: bool = false
	for i in range(shown):
		var p: TransferPlayerListing = results[i]
		if p.player_id == _selected_player_id:
			found_selected = true
		var club_d: Dictionary = CareerManager.management_repo.get_club(p.club_id)
		var short_c: String = str(club_d.get("short_name", "FA"))
		var tag: String = " [LISTED]" if p.transfer_listed else (" [NFS]" if p.availability == TransferPlayerListing.Availability.NOT_FOR_SALE else "")

		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 32)
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.add_theme_font_size_override("font_size", 12)
		row_btn.text = "%-19s | %-3s | A:%2d | OVR:%2d/%2d | %-3s | $%6d%s" % [
			p.get_name().substr(0, 19), p.get_position(), p.get_age(),
			p.get_overall(), p.get_potential(), short_c, p.market_value, tag
		]
		if p.player_id == _selected_player_id:
			row_btn.modulate = Color(1.0, 0.92, 0.55)
		row_btn.pressed.connect(_on_player_row_selected.bind(p.player_id))
		_list_vbox.add_child(row_btn)

	if not found_selected and (_selected_player_id.is_empty() or CareerManager.management_repo.get_player(_selected_player_id) == null):
		_selected_player_id = results[0].player_id
	_refresh_detail()


func _sync_filter_from_controls() -> void:
	_filter.search_name = _search_edit.text.strip_edges()
	_filter.position = POSITION_OPTIONS[clampi(_pos_opt.selected, 0, POSITION_OPTIONS.size() - 1)]
	_filter.min_ovr = OVR_THRESHOLDS[clampi(_ovr_opt.selected, 0, OVR_THRESHOLDS.size() - 1)]
	_filter.max_value = VALUE_LIMITS[clampi(_val_opt.selected, 0, VALUE_LIMITS.size() - 1)]
	_filter.sort_by = SORT_KEYS[clampi(_sort_opt.selected, 0, SORT_KEYS.size() - 1)]
	_filter.sort_desc = (_filter.sort_by != "age")
	_filter.only_listed = _listed_check.button_pressed
	_filter.exclude_club_id = CareerManager.player.current_club_id if CareerManager.player != null else ""


func _refresh_detail() -> void:
	if _selected_player_id.is_empty():
		_detail_title.text = "NO PLAYER SELECTED"
		_detail_meta.text = "Adjust filters to browse available transfer targets."
		_detail_contract.text = ""
		_detail_attrs.text = ""
		_submit_btn.disabled = true
		return

	var prof: Dictionary = CareerManager.get_market_player_profile(_selected_player_id)
	if prof.is_empty():
		_submit_btn.disabled = true
		return

	var ask_price: int = CareerManager.get_player_asking_price(_selected_player_id)
	_detail_title.text = "%s (%s) — OVR %d / POT %d" % [
		str(prof["player_name"]), str(prof["position"]), int(prof["overall"]), int(prof["potential"])
	]
	_detail_meta.text = "Age %d • %s • Foot: %s\nClub: %s (%s)\nRole: %s • Status: %s" % [
		int(prof["age"]), str(prof["nationality"]), str(prof["preferred_foot"]),
		str(prof["club_name"]), str(prof["club_league"]),
		str(prof["squad_role_label"]), str(prof["availability_label"])
	]
	_detail_contract.text = "Value: $%d  |  Est. Ask: ~$%d\nWage: $%d/wk  |  Expires: %s (%dw)  |  Clause: $%d" % [
		int(prof["market_value"]), ask_price, int(prof["weekly_wage"]),
		str(prof["expiration_label"]), int(prof["remaining_weeks"]), int(prof["release_clause"])
	]

	var attrs: Dictionary = prof.get("attributes", {}) as Dictionary
	if str(prof["position"]) == "GK":
		_detail_attrs.text = "KEY ATTRIBUTES:\nREF:%d  DIV:%d  HAN:%d  POS:%d  KCK:%d  STA:%d" % [
			int(attrs.get("gk_reflexes", 50)), int(attrs.get("gk_diving", 50)),
			int(attrs.get("gk_handling", 50)), int(attrs.get("gk_positioning", 50)),
			int(attrs.get("gk_kicking", 50)), int(attrs.get("stamina", 50))
		]
	else:
		_detail_attrs.text = "KEY ATTRIBUTES:\nSPD:%d  ACC:%d  SHO:%d  FIN:%d  PAS:%d\nDRI:%d  CTL:%d  TKL:%d  STR:%d  STA:%d" % [
			int(attrs.get("speed", 50)), int(attrs.get("acceleration", 50)),
			int(attrs.get("shooting", 50)), int(attrs.get("finishing", 50)),
			int(attrs.get("short_passing", 50)), int(attrs.get("dribbling", 50)),
			int(attrs.get("ball_control", 50)), int(attrs.get("tackling", 50)),
			int(attrs.get("strength", 50)), int(attrs.get("stamina", 50))
		]

	_offer_spin.value = maxi(500, ask_price)
	var avail: int = int(prof.get("availability", TransferPlayerListing.Availability.AVAILABLE))
	var blocked: bool = (avail == TransferPlayerListing.Availability.NOT_FOR_SALE or avail == TransferPlayerListing.Availability.UNAVAILABLE)
	_submit_btn.disabled = blocked


func select_player_by_id(player_id: String) -> void:
	_selected_player_id = player_id
	_refresh_detail()


func _on_player_row_selected(player_id: String) -> void:
	AudioManager.play_sfx("ui_click")
	_selected_player_id = player_id
	_feedback_label.text = ""
	_goto_neg_btn.visible = false
	refresh()


func _on_filter_changed(_new_text: String) -> void:
	refresh()


func _on_filter_index_changed(_idx: int) -> void:
	refresh()


func _on_listed_toggled(_pressed: bool) -> void:
	refresh()


func _on_reset_filters() -> void:
	AudioManager.play_sfx("ui_click")
	_search_edit.text = ""
	_pos_opt.selected = 0
	_ovr_opt.selected = 0
	_val_opt.selected = 0
	_sort_opt.selected = 0
	_listed_check.button_pressed = false
	refresh()


func _on_submit_offer_pressed() -> void:
	if _selected_player_id.is_empty():
		return
	var fee: int = int(_offer_spin.value)
	var res: Dictionary = CareerManager.submit_transfer_offer(_selected_player_id, fee)
	if bool(res.get("ok", false)):
		var offer: TransferOfferData = res.get("offer", null) as TransferOfferData
		_last_offer_id = offer.transfer_id if offer != null else ""
		var decision: String = str(res.get("decision", "PENDING"))
		_feedback_label.text = "[%s] %s" % [decision, str(res.get("reason", "Offer sent."))]
		if decision == "ACCEPTED":
			_feedback_label.add_theme_color_override("font_color", Color(0.35, 0.94, 0.60))
		elif decision == "COUNTER_OFFER":
			_feedback_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.26))
		else:
			_feedback_label.add_theme_color_override("font_color", Color(0.98, 0.48, 0.48))
		_goto_neg_btn.visible = not _last_offer_id.is_empty()
		offer_submitted.emit(_last_offer_id)
	else:
		_feedback_label.text = "ERROR: %s" % str(res.get("error", "Offer failed."))
		_feedback_label.add_theme_color_override("font_color", Color(0.98, 0.45, 0.45))


func _on_open_negotiations_pressed() -> void:
	open_negotiations_requested.emit(_last_offer_id)
