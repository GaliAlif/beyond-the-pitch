class_name ContractsView
extends VBoxContainer

## Phase 12 Contract Management UI panel (on-demand refresh only).
## Displays club contracts, expiring alerts, wage bill vs wage budget,
## and full deterministic contract renewal proposals.

var _only_expiring: bool = false
var _selected_player_id: String = ""
var _built: bool = false

var _summary_label: Label
var _all_btn: Button
var _expiring_btn: Button
var _list_vbox: VBoxContainer

# Renewal Inspector
var _detail_title: Label
var _detail_current: Label
var _wage_spin: SpinBox
var _dur_opt: OptionButton
var _role_opt: OptionButton
var _clause_spin: SpinBox
var _bonus_spin: SpinBox
var _renew_btn: Button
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
	title.text = "CONTRACT MANAGEMENT"
	title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.26))
	title.add_theme_font_size_override("font_size", 19)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(title)

	_summary_label = Label.new()
	_summary_label.text = "WAGE BILL: $0 / $0/wk"
	_summary_label.add_theme_color_override("font_color", Color(0.42, 0.94, 0.63))
	_summary_label.add_theme_font_size_override("font_size", 13)
	header_row.add_child(_summary_label)

	# 2. Filter Row
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 8)
	add_child(filter_row)

	_all_btn = Button.new()
	_all_btn.name = "AllContractsBtn"
	_all_btn.text = "ALL CONTRACTS"
	_all_btn.custom_minimum_size = Vector2(140, 30)
	_all_btn.pressed.connect(_set_expiring_filter.bind(false))
	filter_row.add_child(_all_btn)

	_expiring_btn = Button.new()
	_expiring_btn.name = "ExpiringContractsBtn"
	_expiring_btn.text = "EXPIRING / ALERTS"
	_expiring_btn.custom_minimum_size = Vector2(165, 30)
	_expiring_btn.pressed.connect(_set_expiring_filter.bind(true))
	filter_row.add_child(_expiring_btn)

	# 3. Main Split
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 10)
	add_child(split)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.3
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.name = "ContractList"
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_vbox)

	# Right Renewal Panel
	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(360, 0)
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.0
	split.add_child(right_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	right_panel.add_child(vbox)

	_detail_title = Label.new()
	_detail_title.text = "SELECT A CONTRACT"
	_detail_title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.26))
	_detail_title.add_theme_font_size_override("font_size", 16)
	vbox.add_child(_detail_title)

	_detail_current = Label.new()
	_detail_current.text = "Choose any player contract to inspect terms or propose a renewal."
	_detail_current.add_theme_color_override("font_color", Color(0.84, 0.91, 0.98))
	_detail_current.add_theme_font_size_override("font_size", 12)
	_detail_current.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_detail_current)

	vbox.add_child(HSeparator.new())

	var form_title := Label.new()
	form_title.text = "CONTRACT RENEWAL PROPOSAL"
	form_title.add_theme_color_override("font_color", Color(0.45, 0.77, 0.99))
	form_title.add_theme_font_size_override("font_size", 13)
	vbox.add_child(form_title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(grid)

	_wage_spin = _add_spin_row(grid, "Weekly Wage ($):", "RenewWageSpin", 50, 50000, 10, 200)

	var dur_lbl := Label.new()
	dur_lbl.text = "Duration:"
	dur_lbl.add_theme_font_size_override("font_size", 12)
	grid.add_child(dur_lbl)
	_dur_opt = OptionButton.new()
	_dur_opt.name = "RenewDurationOpt"
	for s in range(1, 6):
		_dur_opt.add_item("%d Season%s" % [s, "s" if s > 1 else ""])
	_dur_opt.selected = 1
	grid.add_child(_dur_opt)

	var role_lbl := Label.new()
	role_lbl.text = "Squad Role:"
	role_lbl.add_theme_font_size_override("font_size", 12)
	grid.add_child(role_lbl)
	_role_opt = OptionButton.new()
	_role_opt.name = "RenewRoleOpt"
	for r in range(6):
		_role_opt.add_item(TransferPlayerListing.get_role_label(r))
	grid.add_child(_role_opt)

	_clause_spin = _add_spin_row(grid, "Release Clause ($):", "RenewClauseSpin", 0, 500000, 250, 5000)
	_bonus_spin = _add_spin_row(grid, "Signing Bonus ($):", "RenewBonusSpin", 0, 100000, 100, 0)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	_renew_btn = Button.new()
	_renew_btn.name = "ProposeRenewalBtn"
	_renew_btn.text = "PROPOSE CONTRACT RENEWAL"
	_renew_btn.custom_minimum_size = Vector2(0, 36)
	_renew_btn.pressed.connect(_on_propose_renewal_pressed)
	vbox.add_child(_renew_btn)

	_feedback_label = Label.new()
	_feedback_label.name = "ContractFeedbackLabel"
	_feedback_label.text = ""
	_feedback_label.add_theme_font_size_override("font_size", 12)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_feedback_label)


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


func refresh() -> void:
	_ensure_ui_built()
	if not CareerManager.has_active_career():
		return

	var fin: Dictionary = CareerManager.get_current_club_finances()
	var alerts: Array[Dictionary] = CareerManager.get_expiring_contract_alerts()
	_summary_label.text = "WAGE BILL: $%d / $%d/wk  |  EXPIRING ALERTS: %d" % [
		int(fin.get("weekly_wage_bill", 0)),
		int(fin.get("wage_budget", 0)),
		alerts.size()
	]
	_all_btn.disabled = not _only_expiring
	_expiring_btn.disabled = _only_expiring
	_expiring_btn.text = "EXPIRING / ALERTS (%d)" % alerts.size()

	var contracts: Array[ContractData] = CareerManager.get_club_contracts(_only_expiring)
	for child in _list_vbox.get_children():
		child.queue_free()

	if contracts.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No expiring contracts right now." if _only_expiring else "No active club contracts."
		empty_lbl.add_theme_color_override("font_color", Color(0.7, 0.85, 0.78))
		_list_vbox.add_child(empty_lbl)
		_selected_player_id = ""
		_refresh_detail()
		return

	var cur_s: int = CareerManager.player.season
	var cur_w: int = CareerManager.player.week
	var found_sel: bool = false
	for c in contracts:
		var listing: TransferPlayerListing = CareerManager.management_repo.get_player(c.player_id)
		var p_name: String = listing.get_name() if listing != null else c.player_id
		var pos: String = listing.get_position() if listing != null else "-"
		var ovr: int = listing.get_overall() if listing != null else 0
		var rem: int = c.get_remaining_weeks(cur_s, cur_w)
		var st_str: String = ContractData.get_status_name(c.status)
		if c.player_id == _selected_player_id:
			found_sel = true

		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 32)
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.add_theme_font_size_override("font_size", 12)
		row_btn.text = "%-18s | %-3s | OVR:%2d | $%4d/wk | %s (%dw) [%s]" % [
			p_name.substr(0, 18), pos, ovr, c.weekly_wage, c.get_expiration_date_label(), rem, st_str
		]
		if c.player_id == _selected_player_id:
			row_btn.modulate = Color(1.0, 0.92, 0.55)
		elif c.status == ContractData.ContractStatus.EXPIRING or c.status == ContractData.ContractStatus.EXPIRED:
			row_btn.modulate = Color(1.0, 0.72, 0.55)
		row_btn.pressed.connect(_on_contract_selected.bind(c.player_id))
		_list_vbox.add_child(row_btn)

	if not found_sel:
		_selected_player_id = contracts[0].player_id
	_refresh_detail()


func _refresh_detail() -> void:
	if _selected_player_id.is_empty():
		_detail_title.text = "NO CONTRACT SELECTED"
		_detail_current.text = "Select a player from the contract list."
		_renew_btn.disabled = true
		return

	var listing: TransferPlayerListing = CareerManager.management_repo.get_player(_selected_player_id)
	var c: ContractData = CareerManager.management_repo.get_active_contract(_selected_player_id)
	if listing == null or c == null:
		_renew_btn.disabled = true
		return

	var rem: int = c.get_remaining_weeks(CareerManager.player.season, CareerManager.player.week)
	_detail_title.text = "%s (%s • OVR %d)" % [listing.get_name(), listing.get_position(), listing.get_overall()]
	_detail_current.text = (
		"Contract ID: %s  |  Status: %s\n"
		+ "Current Wage: $%d/wk  |  Role: %s\n"
		+ "Expires: %s (%d weeks remaining)  |  Release Clause: $%d"
	) % [
		c.contract_id, ContractData.get_status_name(c.status),
		c.weekly_wage, TransferPlayerListing.get_role_label(c.squad_role),
		c.get_expiration_date_label(), rem, c.release_clause
	]

	var fair: int = TransferPlayerListing.compute_fair_weekly_wage(listing.player_data, c.squad_role)
	_wage_spin.value = maxi(c.weekly_wage, fair)
	_dur_opt.selected = 1
	_role_opt.selected = clampi(c.squad_role, 0, 5)
	_clause_spin.value = c.release_clause
	_bonus_spin.value = 0
	_renew_btn.disabled = false


func _set_expiring_filter(expiring_only: bool) -> void:
	AudioManager.play_sfx("ui_click")
	_only_expiring = expiring_only
	refresh()


func _on_contract_selected(player_id: String) -> void:
	AudioManager.play_sfx("ui_click")
	_selected_player_id = player_id
	_feedback_label.text = ""
	refresh()


func _on_propose_renewal_pressed() -> void:
	if _selected_player_id.is_empty():
		return
	var wage: int = int(_wage_spin.value)
	var dur: int = _dur_opt.selected + 1
	var role: int = _role_opt.selected
	var clause: int = int(_clause_spin.value)
	var bonus: int = int(_bonus_spin.value)

	var res: Dictionary = CareerManager.renew_player_contract(
		_selected_player_id, wage, dur, role, clause, bonus
	)
	if bool(res.get("ok", false)):
		_feedback_label.text = "RENEWED: %s" % str(res.get("message", "Contract signed!"))
		_feedback_label.add_theme_color_override("font_color", Color(0.35, 0.94, 0.60))
		refresh()
	else:
		_feedback_label.text = str(res.get("error", "Renewal rejected."))
		_feedback_label.add_theme_color_override("font_color", Color(0.98, 0.48, 0.48))
