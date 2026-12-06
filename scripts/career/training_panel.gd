extends VBoxContainer

## Modular Training & Recovery panel controller for CareerDashboard.
## Reads drills and recovery options from CareerManager and reflects live energy/fatigue rules.

@onready var _feedback_label: Label = $FeedbackLabel
@onready var _drills_grid: GridContainer = $Scroll/ContentVBox/DrillsGrid
@onready var _recovery_box: HBoxContainer = $Scroll/ContentVBox/RecoveryBox

var _drill_buttons: Dictionary = {}
var _recovery_buttons: Dictionary = {}


func _ready() -> void:
	_build_drill_cards()
	_build_recovery_cards()
	refresh()


func _build_drill_cards() -> void:
	for child in _drills_grid.get_children():
		child.queue_free()
	_drill_buttons.clear()

	for drill in CareerManager.trainings:
		var drill_id: String = str(drill.get("id", ""))
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 6)
		card.add_child(vbox)

		var title_row := HBoxContainer.new()
		vbox.add_child(title_row)

		var name_lbl := Label.new()
		name_lbl.text = str(drill.get("name", "Drill"))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 16)
		name_lbl.add_theme_color_override("font_color", Color.from_string(str(drill.get("accent_color", "#FACC15")), Color.GOLD))
		title_row.add_child(name_lbl)

		var cat_lbl := Label.new()
		cat_lbl.text = "[%s]" % str(drill.get("category", "General")).to_upper()
		cat_lbl.add_theme_font_size_override("font_size", 12)
		cat_lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.90))
		title_row.add_child(cat_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(drill.get("description", ""))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 12)
		desc_lbl.add_theme_color_override("font_color", Color(0.82, 0.88, 0.96))
		vbox.add_child(desc_lbl)

		var gains_parts: PackedStringArray = PackedStringArray()
		var raw_gains: Variant = drill.get("attribute_gains", {})
		if raw_gains is Dictionary:
			for k in (raw_gains as Dictionary).keys():
				var lbl_name: String = str(PlayerData.ATTRIBUTE_LABELS.get(k, k))
				gains_parts.append("+%d %s" % [int((raw_gains as Dictionary)[k]), lbl_name])

		var meta_lbl := Label.new()
		meta_lbl.text = "Gains: %s | +%d XP\nCost: -%d Energy | +%d Fatigue" % [
			", ".join(gains_parts),
			int(drill.get("xp_reward", 25)),
			int(drill.get("energy_cost", 15)),
			int(drill.get("fatigue_gain", 10))
		]
		meta_lbl.add_theme_font_size_override("font_size", 12)
		meta_lbl.add_theme_color_override("font_color", Color(0.60, 0.92, 0.72))
		vbox.add_child(meta_lbl)

		var train_btn := Button.new()
		train_btn.text = "TRAIN (-%d EN)" % int(drill.get("energy_cost", 15))
		train_btn.custom_minimum_size = Vector2(0, 36)
		train_btn.pressed.connect(_on_train_pressed.bind(drill_id))
		vbox.add_child(train_btn)

		_drills_grid.add_child(card)
		_drill_buttons[drill_id] = train_btn


func _build_recovery_cards() -> void:
	for child in _recovery_box.get_children():
		child.queue_free()
	_recovery_buttons.clear()

	for rec in CareerManager.recovery_options:
		var rec_id: String = str(rec.get("id", ""))
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 6)
		card.add_child(vbox)

		var title := Label.new()
		title.text = str(rec.get("name", "Recovery"))
		title.add_theme_font_size_override("font_size", 16)
		title.add_theme_color_override("font_color", Color(0.35, 0.90, 0.65))
		vbox.add_child(title)

		var desc := Label.new()
		desc.text = str(rec.get("description", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		desc.add_theme_color_override("font_color", Color(0.82, 0.88, 0.96))
		vbox.add_child(desc)

		var cost: int = int(rec.get("money_cost", 0))
		var cost_text: String = "FREE" if cost <= 0 else "$%d" % cost
		var btn := Button.new()
		btn.text = "%s (+%d EN, -%d FAT | %s)" % [
			str(rec.get("name", "Rest")).to_upper(),
			int(rec.get("energy_restore", 30)),
			int(rec.get("fatigue_reduce", 20)),
			cost_text
		]
		btn.custom_minimum_size = Vector2(0, 36)
		btn.pressed.connect(_on_recovery_pressed.bind(rec_id))
		vbox.add_child(btn)

		_recovery_box.add_child(card)
		_recovery_buttons[rec_id] = btn


func refresh() -> void:
	if not is_node_ready() or not CareerManager.has_active_career():
		return

	var p: PlayerData = CareerManager.player
	for drill_id in _drill_buttons.keys():
		var btn: Button = _drill_buttons[drill_id] as Button
		var check: Dictionary = CareerManager.can_train(String(drill_id))
		btn.disabled = not bool(check.get("allowed", false))
		btn.tooltip_text = str(check.get("reason", ""))

	for rec_id in _recovery_buttons.keys():
		var btn: Button = _recovery_buttons[rec_id] as Button
		var opt: Dictionary = CareerManager.get_recovery_by_id(String(rec_id))
		var cost: int = int(opt.get("money_cost", 0))
		var already_fresh: bool = (p.energy >= p.max_energy and p.fatigue <= 0)
		btn.disabled = already_fresh or p.money < cost


func _on_train_pressed(training_id: String) -> void:
	var result: Dictionary = CareerManager.perform_training(training_id)
	if not bool(result.get("ok", false)):
		_feedback_label.text = str(result.get("error", "Cannot perform training."))
		_feedback_label.add_theme_color_override("font_color", Color(0.98, 0.45, 0.45))
		return

	var gain_parts: PackedStringArray = PackedStringArray()
	var gains: Dictionary = result.get("gains", {}) as Dictionary
	for k in gains.keys():
		var val: int = int(gains[k])
		var lbl_name: String = str(PlayerData.ATTRIBUTE_LABELS.get(k, k))
		if val > 0:
			gain_parts.append("%s +%d" % [lbl_name, val])
		else:
			gain_parts.append("%s MAX" % lbl_name)

	var msg: String = "%s complete! %s | +%d XP (OVR %d)" % [
		str(result.get("training_name", "Drill")),
		", ".join(gain_parts),
		int(result.get("xp_gained", 0)),
		int(result.get("new_overall", 50))
	]
	if bool(result.get("fatigued_penalty", false)):
		msg += " [High fatigue reduced gains!]"
	var lvls: Array = result.get("levels_gained", [])
	if not lvls.is_empty():
		msg += " ★ LEVEL UP -> LV.%d!" % int(lvls[lvls.size() - 1])

	_feedback_label.text = msg
	_feedback_label.add_theme_color_override("font_color", Color(0.35, 0.94, 0.60))
	refresh()


func _on_recovery_pressed(recovery_id: String) -> void:
	var result: Dictionary = CareerManager.perform_recovery(recovery_id)
	if not bool(result.get("ok", false)):
		_feedback_label.text = str(result.get("error", "Recovery failed."))
		_feedback_label.add_theme_color_override("font_color", Color(0.98, 0.45, 0.45))
		return

	_feedback_label.text = "%s complete! Restored +%d Energy and reduced -%d Fatigue." % [
		str(result.get("recovery_name", "Recovery")),
		int(result.get("energy_restored", 0)),
		int(result.get("fatigue_reduced", 0))
	]
	_feedback_label.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0))
	refresh()
