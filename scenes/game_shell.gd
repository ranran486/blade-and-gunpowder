extends Node

var menu := preload("res://ui/start_menu.gd").new()
var game: Node2D
var config_hud: GameHud
var launching: bool = false
var transition: int = 0
var loading_return: String = "home"
var config_return: String = "home"
var settings_path: String = "user://combat_settings.cfg"
var wardrobe_path: String = "user://appearance.cfg"
var layout_path: String = TouchControls.LAYOUT_PATH
var foot_path: String = TouchControls.FOOT_LAYOUT_PATH

func _ready() -> void:
	GameUiTheme.install_menu_actions()
	TouchControls.install_actions()
	get_tree().set_quit_on_go_back(false)
	var canvas := CanvasLayer.new(); canvas.layer = 2; add_child(canvas); canvas.add_child(menu)
	menu.action_requested.connect(on_action)

func on_action(action: String) -> void:
	if launching or game != null: return
	if action in ["cpu","training","lan"]: launch(action)
	elif action in ["wardrobe","practice","map","layout"]: open_config(action)
	elif action == "options": menu.show_page("options")
	elif action == "back": menu.show_page("home")

func launch(mode: String) -> void:
	if launching or game != null or not mode in ["cpu","training","lan"]: return
	transition += 1
	var request: int = transition
	loading_return = menu.page
	launching = true; menu.show_loading()
	await get_tree().process_frame; await get_tree().process_frame
	if request != transition: return
	if config_hud != null:
		config_hud.queue_free(); config_hud = null
	TouchControls.release_actions()
	game = load("res://scenes/main.tscn").instantiate()
	game.hud.settings_path = settings_path; game.hud.wardrobe_path = wardrobe_path
	game.hud.layout_save_path = layout_path; game.hud.foot_save_path = foot_path
	add_child(game)
	game.hud.title_requested.connect(return_to_title)
	game.set_mode("waiting" if mode == "lan" else mode)
	if mode == "lan": game.hud.show_lobby()
	menu.hide(); launching = false

func open_config(kind: String) -> void:
	if launching or game != null or not kind in ["wardrobe","practice","map","layout"]: return
	transition += 1
	var request: int = transition
	loading_return = menu.page
	launching = true; menu.show_loading()
	await get_tree().process_frame; await get_tree().process_frame
	if request != transition: return
	if config_hud == null:
		config_hud = GameHud.new(); config_hud.front_end = true
		config_hud.settings_path = settings_path; config_hud.wardrobe_path = wardrobe_path
		config_hud.layout_save_path = layout_path; config_hud.foot_save_path = foot_path
		config_hud.layer = 3; add_child(config_hud)
		config_hud.front_end_back_requested.connect(close_config)
	config_return = "home" if kind == "wardrobe" else "options"
	config_hud.show()
	match kind:
		"wardrobe": config_hud.show_wardrobe()
		"practice": config_hud.show_practice_settings()
		"map": config_hud.show_map_settings()
		"layout": config_hud.show_layout_editor()
	menu.show_backdrop(); launching = false

func close_config() -> void:
	if config_hud != null: config_hud.hide()
	TouchControls.release_actions()
	menu.show_page(config_return)

func return_to_title() -> void:
	if launching: return
	if game != null:
		# Empty reason closes peers without invoking Main's disconnect/restart UI.
		game.room.close()
		game.hud.touch.reset_controls(); game.hud.touch.set_input_enabled(false)
		game.process_mode = Node.PROCESS_MODE_DISABLED; game.hud.hide(); game.hide()
		game.queue_free(); game = null
	TouchControls.release_actions()
	menu.show_page("home")

func go_back() -> void:
	if launching:
		transition += 1; launching = false; menu.show_page(loading_return)
		return
	TouchControls.release_actions()
	if game != null:
		if game.hud.lobby.visible: return_to_title()
		elif game.hud.layout_panel.visible: game.hud.close_layout_editor()
		else: game.hud.set_menu_open(not game.hud.menu.visible)
	elif config_hud != null and config_hud.visible:
		if config_hud.layout_panel.visible: config_hud.close_layout_editor()
		else: config_hud.set_menu_open(true)
	elif menu.page == "options": menu.show_page("home")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and game != null:
		var modal: bool = game.hud.menu.visible or game.hud.lobby.visible or game.hud.layout_panel.visible or game.hud.practice_panel.visible or game.hud.map_panel.visible or game.hud.wardrobe_panel.visible
		# B is the existing gun binding in battle. It cancels only modal UI.
		if event.button_index == JOY_BUTTON_B and not modal: return
		if event.button_index == JOY_BUTTON_START:
			go_back(); get_viewport().set_input_as_handled(); return
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B and event.pressed):
		go_back(); get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if not launching and game == null and (config_hud == null or not config_hud.visible) and menu.page == "home": get_tree().quit()
		else: go_back()
