class_name NegotiationsView
extends VBoxContainer

## Phase 12 Multi-Stage Transfer Negotiation UI panel (on-demand refresh only).
## Supports counter-offers, revised bids, withdrawals, Stage 2 player contract talks,
## atomic transfer completion, and complete negotiation history log.

var _include_closed: bool = true
var _selected_transfer_id: String = ""
var _built: bool = false

var _budget_label: Label
var _active_btn: Button
var _all_btn: Button
var _list_vbox: VBoxContainer

# Detail & Stage Controls
var _detail_title: Label
var _detail_summary: Label
var _stage1_box: VBoxContainer
var _revise_spin: SpinBox
var _revise_btn: Button
var _accept_counter_btn: Button
var _withdraw_btn: Button

var _stage2_box: VBoxContainer
var _wage_spin: SpinBox
var _dur_opt: OptionButton
var _role_opt: OptionButton
var _clause_spin: SpinBox
var _bonus_spin: SpinBox
var _propose_terms_btn: Button
var _complete_btn: Button

var _history_label: Label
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
	title.text = "TRANSFER NEGOTIATIONS"
	title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.26))
	title.add_theme_font_size_override("font_size", 19)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(title)

	_budget_label = Label.new()
	_budget_label.text = "BUDGET: $0 | WAGE ROOM: $0/wk"
	_budget_label.add_theme_color_override("font_color", Color(0.42, 0.94, 0.63))
	_budget_label.add_theme_font_size_override("font_size", 13)
	header_row.add_child(_budget_label)

	# 2. Filter Row
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 8)
	add_child(filter_row)

	_all_btn = Button.new()
	_all_btn.name = "AllOffersBtn"
	_all_btn.text = "ALL NEGOTIATIONS"
	_all_btn.custom_minimum_size = Vector2(150, 30)
	_all_btn.pressed.connect(_set_filter.bind(true))
	filter_row.add_child(_all_btn)

	_active_btn = Button.new()
	_active_btn.name = "ActiveOffersBtn"
	_active_btn.text = "OPEN ONLY"
	_active_btn.custom_minimum_size = Vector2(120, 30)
	_active_btn.pressed.connect(_set_filter.bind(false))
	filter_row.add_child(_active_btn)

	# 3. Main Split
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 10)
	add_child(split)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.name = "OffersList"
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_vbox)

	# Right Workspace
	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(420, 0)
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.35
	split.add_child(right_panel)

	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_panel.add_child(right_scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	right_scroll.add_child(vbox)

	_detail_title = Label.new()
	_detail_title.text = "NO ACTIVE NEGOTIATION SELECTED"
	_detail_title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.26))
	_detail_title.add_theme_font_size_override("font_size", 16)
	vbox.add_child(_detail_title)

	_detail_summary = Label.new()
	_detail_summary.text = "Submit a bid from the Transfer Market to begin club & player negotiations."
	_detail_summary.add_theme_color_override("font_color", Color(0.84, 0.91, 0.98))
	_detail_summary.add_theme_font_size_override("font_size", 12)
	_detail_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_detail_summary)

	# Stage 1: Club Fee Negotiation
	_stage1_box = VBoxContainer.new()
	_stage1_box.add_theme_constant_override("separation", 6)
	_stage1_box.visible = false
	vbox.add_child(_stage1_box)

	var s1_lbl := Label.new()
	s1_lbl.text = "STAGE 1: CLUB FEE NEGOTIATION"
	s1_lbl.add_theme_color_override("font_color", Color(0.45, 0.77, 0.99))
	s1_lbl.add_theme_font_size_override("font_size", 13)
	_stage1_box.add_child(s1_lbl)

	var rev_row := HBoxContainer.new()
	rev_row.add_theme_constant_override("separation", 6)
	_stage1_box.add_child(rev_row)

	_revise_spin = SpinBox.new()
	_revise_spin.name = "RevisedFeeSpin"
	_revise_spin.min_value = 500
	_revise_spin.max_value = 500000
	_revise_spin.step = 250
	_revise_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rev_row.add_child(_revise_spin)

	_revise_btn = Button.new()
	_revise_btn.name = "SubmitRevisedBtn"
	_revise_btn.text = "SUBMIT REVISED BID"
	_revise_btn.custom_minimum_size = Vector2(165, 32)
	_revise_btn.pressed.connect(_on_revise_pressed)
	rev_row.add_child(_revise_btn)

	var s1_btns := HBoxContainer.new()
	s1_btns.add_theme_constant_override("separation", 6)
	_stage1_box.add_child(s1_btns)

	_accept_counter_btn = Button.new()
	_accept_counter_btn.name = "AcceptCounterBtn"
	_accept_counter_btn.text = "ACCEPT COUNTER"
	_accept_counter_btn.custom_minimum_size = Vector2(0, 32)
	_accept_counter_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_accept_counter_btn.pressed.connect(_on_accept_counter_pressed)
	s1_btns.add_child(_accept_counter_btn)

	_withdraw_btn = Button.new()
	_withdraw_btn.name = "WithdrawOfferBtn"
	_withdraw_btn.text = "WITHDRAW"
	_withdraw_btn.custom_minimum_size = Vector2(115, 32)
	_withdraw_btn.pressed.connect(_on_withdraw_pressed)
	s1_btns.add_child(_withdraw_btn)

	# Stage 2: Player Personal Contract Negotiation
	_stage2_box = VBoxContainer.new()
	_stage2_box.add_theme_constant_override("separation", 6)
	_stage2_box.visible = false
	vbox.add_child(_stage2_box)

	var s2_lbl := Label.new()
	s2_lbl.text = "STAGE 2: PERSONAL CONTRACT TERMS"
	s2_lbl.add_theme_color_override("font_color", Color(0.35, 0.94, 0.60))
	s2_lbl.add_theme_font_size_override("font_size", 13)
	_stage2_box.add_child(s2_lbl)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 5)
	_stage2_box.add_child(grid)

	_wage_spin = _add_spin_row(grid, "Weekly Wage ($):", "NegWageSpin", 50, 50000, 10, 250)

	var dur_lbl := Label.new()
	dur_lbl.text = "Duration:"
	dur_lbl.add_theme_font_size_override("font_size", 12)
	grid.add_child(dur_lbl)
	_dur_opt = OptionButton.new()
	_dur_opt.name = "NegDurationOpt"
	for s in range(1, 6):
		_dur_opt.add_item("%d Season%s" % [s, "s" if s > 1 else ""])
	_dur_opt.selected = 1
	grid.add_child(_dur_opt)

	var role_lbl := Label.new()
	role_lbl.text = "Squad Role:"
	role_lbl.add_theme_font_size_override("font_size", 12)
	grid.add_child(role_lbl)
	_role_opt = OptionButton.new()
	_role_opt.name = "NegRoleOpt"
	for r in range(6):
		_role_opt.add_item(TransferPlayerListing.get_role_label(r))
	_role_opt.selected = 2
	grid.add_child(_role_opt)

	_clause_spin = _add_spin_row(grid, "Release Clause ($):", "NegClauseSpin", 0, 500000, 250, 6000)
	_bonus_spin = _add_spin_row(grid, "Signing Bonus ($):", "NegBonusSpin", 0, 100000, 100, 0)

	var s2_btns := HBoxContainer.new()
	s2_btns.add_theme_constant_override("separation", 6)
	_stage2_box.add_child(s2_btns)

	_propose_terms_btn = Button.new()
	_propose_terms_btn.name = "ProposeTermsBtn"
	_propose_terms_btn.text = "PROPOSE TERMS"
	_propose_terms_btn.custom_minimum_size = Vector2(0, 34)
	_propose_terms_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_propose_terms_btn.pressed.connect(_on_propose_terms_pressed)
	s2_btns.add_child(_propose_terms_btn)

	_complete_btn = Button.new()
	_complete_btn.name = "CompleteTransferBtn"
	_complete_btn.text = "COMPLETE TRANSFER"
	_complete_btn.custom_minimum_size = Vector2(0, 34)
	_complete_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_complete_btn.pressed.connect(_on_complete_transfer_pressed)
	s2_btns.add_child(_complete_btn)

	var withdraw2_btn := Button.new()
	withdraw2_btn.text = "WITHDRAW DEAL"
	withdraw2_btn.custom_minimum_size = Vector2(0, 28)
	withdraw2_btn.pressed.connect(_on_withdraw_pressed)
	_stage2_box.add_child(withdraw2_btn)

	_feedback_label = Label.new()
	_feedback_label.name = "NegFeedbackLabel"
	_feedback_label.text = ""
	_feedback_label.add_theme_font_size_override("font_size", 12)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_feedback_label)

	vbox.add_child(HSeparator.new())

	var hist_title := Label.new()
	hist_title.text = "NEGOTIATION HISTORY"
	hist_title.add_theme_color_override("font_color", Color(0.68, 0.84, 0.98))
	hist_title.add_theme_font_size_override("font_size", 12)
	vbox.add_child(hist_title)

	_history_label = Label.new()
	_history_label.text = "-"
	_history_label.add_theme_color_override("font_color", Color(0.78, 0.86, 0.94))
	_history_label.add_theme_font_size_override("font_size", 11)
	_history_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_history_label)


func _add_spin_row(grid: GridContainer, label_text: String, node_name: String, min_v: float, max_v: float, step_v: float, init_v: float) -> SpinBox:
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 12)
	grid.add_child(lbl)
	var spin := SpinBox.new()
	spin.name = node_name
	spin.min_value = min_v
	spin.max_value = max_v
	spin.step = step_v
	spin.value = init_v
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(spin)
	return spin


func select_offer(transfer_id: String) -> void:
	_selected_transfer_id = transfer_id
	refresh()


func refresh() -> void:
	_ensure_ui_built()
	if not CareerManager.has_active_career():
		return

	var fin: Dictionary = CareerManager.get_current_club_finances()
	_budget_label.text = "BUDGET: $%d  |  WAGE ROOM: $%d/wk" % [
		int(fin.get("transfer_budget", 0)),
		int(fin.get("wage_remaining", 0))
	]
	_all_btn.disabled = _include_closed
	_active_btn.disabled = not _include_closed

	var offers: Array[TransferOfferData] = CareerManager.get_club_offers(_include_closed)
	for child in _list_vbox.get_children():
		child.queue_free()

	if offers.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No transfer negotiations yet.\nOpen Transfer Market to submit an offer."
		empty_lbl.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_vbox.add_child(empty_lbl)
		_selected_transfer_id = ""
		_refresh_detail()
		return

	var found: bool = false
	for o in offers:
		var listing: TransferPlayerListing = CareerManager.management_repo.get_player(o.player_id)
		var p_name: String = listing.get_name() if listing != null else o.player_id
		var st_name: String = TransferOfferData.get_status_name(o.status)
		var fee_shown: int = o.counter_fee if o.status == TransferOfferData.OfferStatus.COUNTER_OFFER else o.negotiated_fee
		if o.transfer_id == _selected_transfer_id:
			found = true

		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 34)
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.add_theme_font_size_override("font_size", 12)
		row_btn.text = "%s | %-15s | $%6d | %s" % [
			o.transfer_id, p_name.substr(0, 15), fee_shown, st_name
		]
		if o.transfer_id == _selected_transfer_id:
			row_btn.modulate = Color(1.0, 0.92, 0.55)
		elif o.status == TransferOfferData.OfferStatus.COMPLETED:
			row_btn.modulate = Color(0.55, 0.95, 0.72)
		elif o.status == TransferOfferData.OfferStatus.COUNTER_OFFER:
			row_btn.modulate = Color(1.0, 0.85, 0.45)
		elif o.status == TransferOfferData.OfferStatus.REJECTED or o.status == TransferOfferData.OfferStatus.WITHDRAWN:
			row_btn.modulate = Color(0.85, 0.58, 0.58)
		row_btn.pressed.connect(_on_offer_selected.bind(o.transfer_id))
		_list_vbox.add_child(row_btn)

	if not found:
		_selected_transfer_id = offers[0].transfer_id
	_refresh_detail()


func _refresh_detail() -> void:
	if _selected_transfer_id.is_empty() or not CareerManager.management_repo.offers_by_id.has(_selected_transfer_id):
		_detail_title.text = "NO NEGOTIATION SELECTED"
		_detail_summary.text = "Submit an offer in Transfer Market to negotiate a permanent signing."
		_stage1_box.visible = false
		_stage2_box.visible = false
		_history_label.text = "-"
		return

	var o: TransferOfferData = CareerManager.management_repo.offers_by_id[_selected_transfer_id] as TransferOfferData
	var listing: TransferPlayerListing = CareerManager.management_repo.get_player(o.player_id)
	var seller: Dictionary = CareerManager.management_repo.get_club(o.selling_club_id)
	var p_name: String = listing.get_name() if listing != null else o.player_id
	var st_name: String = TransferOfferData.get_status_name(o.status)

	_detail_title.text = "%s — %s [%s]" % [o.transfer_id.to_upper(), p_name, st_name]
	_detail_summary.text = (
		"Selling Club: %s  |  Round %d/%d\n"
		+ "Initial Bid: $%d  |  Current Fee: $%d  |  Counter: $%d\n"
		+ "Latest: %s"
	) % [
		str(seller.get("name", o.selling_club_id)), o.round_count, TransferNegotiationSystem.MAX_NEGOTIATION_ROUNDS,
		o.initial_offer, o.negotiated_fee, o.counter_fee, o.last_response_reason
	]

	var is_s1: bool = (o.status == TransferOfferData.OfferStatus.COUNTER_OFFER or o.status == TransferOfferData.OfferStatus.PENDING)
	var is_s2: bool = (o.status == TransferOfferData.OfferStatus.ACCEPTED)
	_stage1_box.visible = is_s1
	_stage2_box.visible = is_s2

	if is_s1:
		var suggested: int = o.counter_fee if o.counter_fee > 0 else (o.negotiated_fee + 500)
		_revise_spin.value = suggested
		_accept_counter_btn.visible = (o.status == TransferOfferData.OfferStatus.COUNTER_OFFER and o.counter_fee > 0)
		_accept_counter_btn.text = "ACCEPT COUNTER ($%d)" % o.counter_fee
	elif is_s2 and listing != null:
		var fair: int = TransferPlayerListing.compute_fair_weekly_wage(listing.player_data, TransferPlayerListing.SquadRole.REGULAR_STARTER)
		if not o.proposed_contract.is_empty():
			_wage_spin.value = int(o.proposed_contract.get("weekly_wage", fair))
			_dur_opt.selected = clampi(int(o.proposed_contract.get("duration_seasons", 2)) - 1, 0, 4)
			_role_opt.selected = clampi(int(o.proposed_contract.get("squad_role", 2)), 0, 5)
			_clause_spin.value = int(o.proposed_contract.get("release_clause", int(listing.market_value * 1.5)))
			_bonus_spin.value = int(o.proposed_contract.get("signing_bonus", 0))
		else:
			_wage_spin.value = maxi(150, int(ceil(float(fair) * 1.15 / 10.0)) * 10)
			_clause_spin.value = int(round(float(listing.market_value) * 1.5 / 50.0)) * 50
			_bonus_spin.value = 0
		var agreed: bool = bool(o.proposed_contract.get("player_accepted", false))
		_complete_btn.disabled = not agreed

	var lines: PackedStringArray = PackedStringArray()
	for entry in o.negotiation_history:
		lines.append("[%s] %s %s ($%d): %s" % [
			str(entry.get("date", "")),
			str(entry.get("actor", "")),
			str(entry.get("action", "")),
			int(entry.get("amount", 0)),
			str(entry.get("note", ""))
		])
	_history_label.text = "\n".join(lines) if not lines.is_empty() else "-"


func _set_filter(include_closed: bool) -> void:
	AudioManager.play_sfx("ui_click")
	_include_closed = include_closed
	refresh()


func _on_offer_selected(transfer_id: String) -> void:
	AudioManager.play_sfx("ui_click")
	_selected_transfer_id = transfer_id
	_feedback_label.text = ""
	refresh()


func _on_revise_pressed() -> void:
	var res: Dictionary = CareerManager.revise_transfer_offer(_selected_transfer_id, int(_revise_spin.value))
	_show_result_feedback(res)
	refresh()


func _on_accept_counter_pressed() -> void:
	var res: Dictionary = CareerManager.accept_transfer_counter(_selected_transfer_id)
	_show_result_feedback(res)
	refresh()


func _on_withdraw_pressed() -> void:
	var res: Dictionary = CareerManager.withdraw_transfer_offer(_selected_transfer_id)
	_show_result_feedback(res)
	refresh()


func _on_propose_terms_pressed() -> void:
	var res: Dictionary = CareerManager.propose_transfer_player_contract(
		_selected_transfer_id,
		int(_wage_spin.value),
		_dur_opt.selected + 1,
		_role_opt.selected,
		int(_clause_spin.value),
		int(_bonus_spin.value)
	)
	if bool(res.get("ok", false)):
		var accepted: bool = bool(res.get("accepted", false))
		_feedback_label.text = str(res.get("reason", ""))
		_feedback_label.add_theme_color_override("font_color", Color(0.35, 0.94, 0.60) if accepted else Color(0.98, 0.72, 0.28))
	else:
		_show_result_feedback(res)
	refresh()


func _on_complete_transfer_pressed() -> void:
	var res: Dictionary = CareerManager.complete_transfer_deal(_selected_transfer_id)
	if bool(res.get("ok", false)):
		var rec: Dictionary = res.get("record", {}) as Dictionary
		_feedback_label.text = "TRANSFER COMPLETE! %s signed for $%d (tx: %s)." % [
			str(rec.get("player_name", "Player")), int(rec.get("fee", 0)), str(res.get("transaction_id", ""))
		]
		_feedback_label.add_theme_color_override("font_color", Color(0.35, 0.94, 0.60))
	else:
		_show_result_feedback(res)
	refresh()


func _show_result_feedback(res: Dictionary) -> void:
	if bool(res.get("ok", false)):
		_feedback_label.text = str(res.get("reason", "Action completed."))
		_feedback_label.add_theme_color_override("font_color", Color(0.45, 0.92, 0.68))
	else:
		_feedback_label.text = "ERROR: %s" % str(res.get("error", "Action failed."))
		_feedback_label.add_theme_color_override("font_color", Color(0.98, 0.48, 0.48))
