extends Control

## Career Dashboard scene controller: Displays live player HUD and handles
## Profile, Training, Matchday, Career News, and Save navigation.

const ATTRIBUTE_BAR_SCENE: PackedScene = preload("res://scenes/ui/attribute_bar.tscn")
const USER_SPRITE: Texture2D = preload("res://assets/sprites/player_user.png")
const GK_SPRITE: Texture2D = preload("res://assets/sprites/player_gk.png")

# Top HUD references
@onready var _player_sprite: TextureRect = $Margin/RootVBox/TopHUD/HUDHBox/PlayerSprite
@onready var _player_name_label: Label = $Margin/RootVBox/TopHUD/HUDHBox/IdentityBox/PlayerNameLabel
@onready var _player_sub_label: Label = $Margin/RootVBox/TopHUD/HUDHBox/IdentityBox/PlayerSubLabel
@onready var _ovr_label: Label = $Margin/RootVBox/TopHUD/HUDHBox/OvrBox/OvrValueLabel
@onready var _level_xp_label: Label = $Margin/RootVBox/TopHUD/HUDHBox/BarsBox/XpLabel
@onready var _xp_bar: ProgressBar = $Margin/RootVBox/TopHUD/HUDHBox/BarsBox/XpBar
@onready var _energy_label: Label = $Margin/RootVBox/TopHUD/HUDHBox/BarsBox/EnergyLabel
@onready var _energy_bar: ProgressBar = $Margin/RootVBox/TopHUD/HUDHBox/BarsBox/EnergyBar
@onready var _status_meta_label: Label = $Margin/RootVBox/TopHUD/HUDHBox/EconomyBox/StatusMetaLabel
@onready var _money_label: Label = $Margin/RootVBox/TopHUD/HUDHBox/EconomyBox/MoneyLabel

# Sidebar Navigation Buttons
@onready var _btn_profile: Button = $Margin/RootVBox/BodyHBox/NavPanel/NavVBox/ProfileBtn
@onready var _btn_training: Button = $Margin/RootVBox/BodyHBox/NavPanel/NavVBox/TrainingBtn
@onready var _btn_matchday: Button = $Margin/RootVBox/BodyHBox/NavPanel/NavVBox/MatchdayBtn
@onready var _btn_news: Button = $Margin/RootVBox/BodyHBox/NavPanel/NavVBox/NewsBtn
@onready var _btn_transfers: Button = $Margin/RootVBox/BodyHBox/NavPanel/NavVBox/TransfersBtn
@onready var _btn_negotiations: Button = $Margin/RootVBox/BodyHBox/NavPanel/NavVBox/NegotiationsBtn
@onready var _btn_contracts: Button = $Margin/RootVBox/BodyHBox/NavPanel/NavVBox/ContractsBtn
@onready var _btn_squad: Button = $Margin/RootVBox/BodyHBox/NavPanel/NavVBox/SquadBtn
@onready var _btn_save: Button = $Margin/RootVBox/BodyHBox/NavPanel/NavVBox/SaveBtn
@onready var _btn_menu: Button = $Margin/RootVBox/BodyHBox/NavPanel/NavVBox/MenuBtn
@onready var _toast_label: Label = $Margin/RootVBox/BodyHBox/NavPanel/NavVBox/ToastLabel

# Tab Views
@onready var _content_stack: Control = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack
@onready var _profile_view: VBoxContainer = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/ProfileView
@onready var _training_view: VBoxContainer = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/TrainingView
@onready var _matchday_view: VBoxContainer = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/MatchdayView
@onready var _news_view: VBoxContainer = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/NewsView

# Profile Tab Widgets
@onready var _career_stats_label: Label = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/ProfileView/StatsPanel/CareerStatsLabel
@onready var _profile_attr_grid: GridContainer = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/ProfileView/AttrScroll/ProfileAttrGrid

# Matchday Tab Widgets
@onready var _match_fixture_label: Label = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/MatchdayView/FixturePanel/FixtureVBox/MatchFixtureLabel
@onready var _match_details_label: Label = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/MatchdayView/FixturePanel/FixtureVBox/MatchDetailsLabel
@onready var _match_warning_label: Label = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/MatchdayView/FixturePanel/FixtureVBox/MatchWarningLabel
@onready var _kickoff_button: Button = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/MatchdayView/FixturePanel/FixtureVBox/KickoffButton

# Career News Widgets
@onready var _news_list: VBoxContainer = $Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/NewsView/NewsScroll/NewsList

var _profile_attr_bars: Dictionary = {}
var _active_tab: String = "profile"
var _transfer_market_view: TransferMarketView = null
var _negotiations_view: NegotiationsView = null
var _contracts_view: ContractsView = null
var _squad_management_view: SquadManagementView = null


func _ready() -> void:
	if not CareerManager.has_active_career():
		GameManager.go_to_main_menu()
		return

	CareerManager.ensure_management_initialized()
	_build_profile_attribute_grid()
	_mount_management_views()

	_btn_profile.pressed.connect(_show_tab.bind("profile"))
	_btn_training.pressed.connect(_show_tab.bind("training"))
	_btn_matchday.pressed.connect(_show_tab.bind("matchday"))
	_btn_news.pressed.connect(_show_tab.bind("news"))
	_btn_transfers.pressed.connect(_show_tab.bind("transfers"))
	_btn_negotiations.pressed.connect(_show_tab.bind("negotiations"))
	_btn_contracts.pressed.connect(_show_tab.bind("contracts"))
	_btn_squad.pressed.connect(_show_tab.bind("squad"))
	_btn_save.pressed.connect(_on_save_pressed)
	_btn_menu.pressed.connect(_on_menu_pressed)
	_kickoff_button.pressed.connect(_on_kickoff_pressed)

	CareerManager.player_updated.connect(_on_player_updated)
	CareerManager.management_updated.connect(_on_management_updated)
	AudioManager.play_bgm("menu")

	_refresh_all()
	_show_tab("profile")


func _exit_tree() -> void:
	if CareerManager.player_updated.is_connected(_on_player_updated):
		CareerManager.player_updated.disconnect(_on_player_updated)
	if CareerManager.management_updated.is_connected(_on_management_updated):
		CareerManager.management_updated.disconnect(_on_management_updated)


func _mount_management_views() -> void:
	_transfer_market_view = TransferMarketView.new()
	_transfer_market_view.name = "TransferMarketView"
	_transfer_market_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transfer_market_view.visible = false
	_transfer_market_view.open_negotiations_requested.connect(_on_open_negotiations_requested)
	_content_stack.add_child(_transfer_market_view)

	_negotiations_view = NegotiationsView.new()
	_negotiations_view.name = "NegotiationsView"
	_negotiations_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_negotiations_view.visible = false
	_content_stack.add_child(_negotiations_view)

	_contracts_view = ContractsView.new()
	_contracts_view.name = "ContractsView"
	_contracts_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_contracts_view.visible = false
	_content_stack.add_child(_contracts_view)

	_squad_management_view = SquadManagementView.new()
	_squad_management_view.name = "SquadManagementView"
	_squad_management_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_squad_management_view.visible = false
	_content_stack.add_child(_squad_management_view)


func _build_profile_attribute_grid() -> void:
	for child in _profile_attr_grid.get_children():
		child.queue_free()
	_profile_attr_bars.clear()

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
			var bar: AttributeBar = ATTRIBUTE_BAR_SCENE.instantiate() as AttributeBar
			group_box.add_child(bar)
			_profile_attr_bars[String(attr_key)] = bar

		_profile_attr_grid.add_child(group_box)


func _show_tab(tab_name: String) -> void:
	AudioManager.play_sfx("ui_click")
	_active_tab = tab_name
	_profile_view.visible = (tab_name == "profile")
	_training_view.visible = (tab_name == "training")
	_matchday_view.visible = (tab_name == "matchday")
	_news_view.visible = (tab_name == "news")
	if _transfer_market_view != null:
		_transfer_market_view.visible = (tab_name == "transfers")
	if _negotiations_view != null:
		_negotiations_view.visible = (tab_name == "negotiations")
	if _contracts_view != null:
		_contracts_view.visible = (tab_name == "contracts")
	if _squad_management_view != null:
		_squad_management_view.visible = (tab_name == "squad")

	_btn_profile.disabled = (tab_name == "profile")
	_btn_training.disabled = (tab_name == "training")
	_btn_matchday.disabled = (tab_name == "matchday")
	_btn_news.disabled = (tab_name == "news")
	_btn_transfers.disabled = (tab_name == "transfers")
	_btn_negotiations.disabled = (tab_name == "negotiations")
	_btn_contracts.disabled = (tab_name == "contracts")
	_btn_squad.disabled = (tab_name == "squad")

	_refresh_all()
	_refresh_active_management_view()


func _on_open_negotiations_requested(transfer_id: String) -> void:
	_show_tab("negotiations")
	if _negotiations_view != null and not transfer_id.is_empty():
		_negotiations_view.select_offer(transfer_id)


func _on_player_updated(_player: PlayerData) -> void:
	_refresh_all()


func _on_management_updated() -> void:
	_refresh_nav_badges()
	_refresh_active_management_view()


func _refresh_nav_badges() -> void:
	if not CareerManager.has_active_career():
		return
	var open_offers: int = CareerManager.get_club_offers(false).size()
	var expiring_cnt: int = CareerManager.get_expiring_contract_alerts().size()
	_btn_negotiations.text = ("NEGOTIATIONS (%d)" % open_offers) if open_offers > 0 else "NEGOTIATIONS"
	_btn_contracts.text = ("CONTRACTS (%d!)" % expiring_cnt) if expiring_cnt > 0 else "CONTRACTS"


func _refresh_active_management_view() -> void:
	match _active_tab:
		"transfers":
			if _transfer_market_view != null:
				_transfer_market_view.refresh()
		"negotiations":
			if _negotiations_view != null:
				_negotiations_view.refresh()
		"contracts":
			if _contracts_view != null:
				_contracts_view.refresh()
		"squad":
			if _squad_management_view != null:
				_squad_management_view.refresh()


func _refresh_all() -> void:
	if not CareerManager.has_active_career():
		return
	var p: PlayerData = CareerManager.player
	var club: Dictionary = CareerManager.get_current_club()

	# Top HUD
	_player_sprite.texture = GK_SPRITE if p.position == "GK" else USER_SPRITE
	_player_name_label.text = "%s  (%s)" % [p.player_name, p.position]
	_player_sub_label.text = "Age %d • %s • %s • %s • S%d W%d" % [
		p.age,
		p.nationality,
		str(club.get("name", "Garuda Youth FC")),
		p.squad_status,
		p.season,
		p.week
	]
	_ovr_label.text = str(p.calculate_overall())

	_level_xp_label.text = "LV.%d   XP: %d / %d" % [p.level, p.xp, p.xp_to_next_level]
	_xp_bar.max_value = float(maxi(1, p.xp_to_next_level))
	_xp_bar.value = float(p.xp)
	_xp_bar.modulate = Color(0.32, 0.78, 1.0)

	_energy_label.text = "ENERGY: %d/%d   FATIGUE: %d%%" % [p.energy, p.max_energy, p.fatigue]
	_energy_bar.max_value = float(p.max_energy)
	_energy_bar.value = float(p.energy)
	if p.energy <= 20:
		_energy_bar.modulate = Color(0.95, 0.35, 0.35)
	elif p.energy <= 50:
		_energy_bar.modulate = Color(0.98, 0.78, 0.25)
	else:
		_energy_bar.modulate = Color(0.24, 0.90, 0.54)

	_status_meta_label.text = "POT: %d • FORM: %d • MORALE: %d • CONF: %d%% • REP: %d" % [
		p.potential, p.form, p.morale, p.manager_confidence, p.reputation
	]
	_money_label.text = "MONEY: $%d   ($%d/wk)" % [p.money, int(club.get("weekly_wage", 150))]

	# Profile Career Stats & Attributes
	var obj_line: String = ""
	if not p.club_objective.is_empty():
		var obj_prog: int = CareerProgressionSystem.get_objective_progress(p, p.club_objective)
		var obj_tgt: int = maxi(1, int(p.club_objective.get("target", 1)))
		var obj_done: String = " [COMPLETE]" if bool(p.club_objective.get("completed", false)) else ""
		obj_line = "\nCLUB OBJECTIVE: %s (%d/%d)%s   |   MILESTONES: %d" % [
			str(p.club_objective.get("title", "Season Target")),
			mini(obj_prog, obj_tgt), obj_tgt, obj_done, p.unlocked_milestones.size()
		]

	_career_stats_label.text = (
		"APPS: %d (%d ST / %d SUB • %d')  W:%d D:%d L:%d  |  G:%d  A:%d  MOTM:%d  CS:%d\n"
		+ "SHOTS:%d (%d SOT)  |  PASS:%d/%d (%.0f%%)  |  TKL:%d  INT:%d  SV:%d  |  Y:%d R:%d  |  AVG:%.1f (BEST:%.1f)"
		+ obj_line
	) % [
		p.matches_played, p.starts, p.sub_appearances, p.minutes_played,
		p.wins, p.draws, p.losses, p.goals, p.assists, p.man_of_the_match_awards, p.clean_sheets,
		p.shots, p.shots_on_target, p.passes_completed, p.passes_attempted, p.get_pass_accuracy(),
		p.tackles, p.career_interceptions, p.saves, p.yellow_cards, p.red_cards,
		p.get_average_rating(), p.best_match_rating
	]

	for attr_key in _profile_attr_bars.keys():
		var bar: AttributeBar = _profile_attr_bars[attr_key] as AttributeBar
		var label_text: String = str(PlayerData.ATTRIBUTE_LABELS.get(attr_key, attr_key))
		bar.set_attribute(label_text, p.get_attribute(String(attr_key)))

	# Training panel refresh
	if _training_view.has_method("refresh"):
		_training_view.call("refresh")

	# Matchday tab refresh
	_refresh_matchday(club)

	# Career News tab refresh
	_refresh_news(p)
	_refresh_nav_badges()


func _refresh_matchday(home_club: Dictionary) -> void:
	var away_club: Dictionary = CareerManager.get_next_opponent_club()
	_match_fixture_label.text = "%s (%d)   VS   %s (%d)" % [
		str(home_club.get("name", "Garuda Youth FC")),
		int(home_club.get("rating", 58)),
		str(away_club.get("name", "Persibaya United U19")),
		int(away_club.get("rating", 60))
	]
	_match_details_label.text = (
		"Competition: %s\n"
		+ "Stadium: %s   •   Match Duration: 90 Simulated Minutes (90s)\n"
		+ "Energy Cost: -%d Energy   |   Minimum Required: %d Energy\n\n"
		+ "Controls (PC): WASD Move | SPACE Shoot | J Pass | K Sprint | L Tackle\n"
		+ "Controls (Android): On-Screen Virtual Joystick & Action Buttons"
	) % [
		str(away_club.get("league", "Nusantara Youth League")),
		str(home_club.get("stadium", "Lapangan Merdeka")),
		CareerManager.MATCH_ENERGY_COST,
		CareerManager.MIN_MATCH_ENERGY
	]

	var check: Dictionary = CareerManager.can_play_match()
	var allowed: bool = bool(check.get("allowed", false))
	_kickoff_button.disabled = not allowed
	_match_warning_label.text = "" if allowed else str(check.get("reason", ""))


func _refresh_news(p: PlayerData) -> void:
	for child in _news_list.get_children():
		child.queue_free()

	if p.news_feed.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No career news yet. Train and play matches to make headlines!"
		_news_list.add_child(empty_lbl)
		return

	for item in p.news_feed:
		var card := PanelContainer.new()
		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		card.add_child(vbox)

		var header := Label.new()
		header.text = "[S%d W%d • %s]  %s" % [
			int(item.get("season", 1)),
			int(item.get("week", 1)),
			str(item.get("category", "Career")).to_upper(),
			str(item.get("headline", "Headline"))
		]
		header.add_theme_color_override("font_color", Color(0.98, 0.82, 0.26))
		header.add_theme_font_size_override("font_size", 15)
		vbox.add_child(header)

		var body := Label.new()
		body.text = str(item.get("body", ""))
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_theme_font_size_override("font_size", 13)
		body.add_theme_color_override("font_color", Color(0.86, 0.91, 0.98))
		vbox.add_child(body)

		_news_list.add_child(card)


func _on_save_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	var result: Dictionary = CareerManager.save_current_career()
	if bool(result.get("ok", false)):
		_toast_label.text = "SAVED TO DISK!"
		_toast_label.add_theme_color_override("font_color", Color(0.35, 0.94, 0.60))
	else:
		_toast_label.text = "SAVE ERROR: %s" % str(result.get("error", ""))
		_toast_label.add_theme_color_override("font_color", Color(0.98, 0.45, 0.45))


func _on_menu_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	CareerManager.save_current_career()
	GameManager.go_to_main_menu()


func _on_kickoff_pressed() -> void:
	var check: Dictionary = CareerManager.can_play_match()
	if not bool(check.get("allowed", false)):
		_match_warning_label.text = str(check.get("reason", "Cannot play match."))
		return
	AudioManager.play_sfx("whistle")
	GameManager.go_to_match()
