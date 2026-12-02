class_name GameHud
extends CanvasLayer

signal choose_mode(mode: String)
signal restart_requested()
signal host_requested()
signal join_requested(ip: String)
signal leave_requested()
signal lobby_requested()
signal map_changed(index: int)
signal title_requested()
signal front_end_back_requested()
signal difficulty_applied(index: int)
signal training_applied(index: int)
signal swords_only_applied(enabled: bool)

var front_end: bool = false
var readout := BattleReadout.new()
var backdrop := ColorRect.new()
var menu_note: Label
var menu_actions: Dictionary = {}
var event_text: String = ""
var event_age: float = 0.0
var persistent_event: bool = false

var wardrobe_path: String = "user://appearance.cfg"
var wardrobe_panel := WardrobePanel.new()

var touch := TouchControls.new()
var left_status: Label
var right_status: Label
var clock: Label
var message: Label
var mode_title: Label
var lobby := Panel.new()
var address := LineEdit.new()
var lobby_status: Label
var font: Font = SystemFont.new()
var menu := Panel.new()
var layout_panel := Panel.new()
var layout_sliders: Array[HSlider] = []
var layout_labels: Array[Label] = []
var layout_heading: Label
var menu_toggle: SymbolButton
var menu_first: Button
var host_button: Button
var screen_size := Vector2(640,360)
var viewport_extent := Vector2.ZERO
var safe_area := Rect2()
var safe_area_override := Rect2() # Desktop device-layout probes only; empty uses the platform.
var editing_foot: bool = false
var foot_save_path: String = TouchControls.FOOT_LAYOUT_PATH
var layout_save_path: String = TouchControls.LAYOUT_PATH
var collision_toggle := SymbolToggle.new()
var cpu_swords_only_toggle := SymbolToggle.new()
var practice_panel := Panel.new()
var training_picker := SymbolChoice.new()
var difficulty_picker := SymbolChoice.new()
var practice_description: Label
var settings_path: String = "user://combat_settings.cfg"
var map_panel := Panel.new()
var map_picker := SymbolChoice.new()
var weather_toggle := SymbolToggle.new()
var map_description: Label
var preferred_map_id: String = "field_day"
var map_is_remote: bool = false
var settings_navigation := Control.new()
var settings_buttons: Dictionary = {}
var confirmation := Panel.new()
var confirmation_accept: Button
var confirmation_cancel: Button
var confirmation_note := Label.new()
var confirmation_action: Callable
var confirmation_focus: Control
var settings_controls: Dictionary = {}
var hint := Label.new()
var hint_left: float = 0.0
var network_role: String = "offline"
var current_mode: String = "training"
var page_transition: Tween
var pending_choice: Dictionary = {}
var committed_difficulty: int = 1
var committed_training: int = 0
var committed_swords: bool = false

func _ready() -> void:
	GameUiTheme.install_menu_actions()
	backdrop.color = Color(0.025,0.035,0.04,.88)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop); backdrop.hide()
	add_child(touch)
	add_child(readout)
	left_status = readout.left_label; right_status = readout.right_label
	clock = readout.clock_label; mode_title = readout.mode_label
	menu.position = Vector2(112,26)
	menu.size = Vector2(416,308)
	add_child(menu)
	menu.hide()
	for panel in [menu,lobby,layout_panel,practice_panel,map_panel]:
		panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
		panel.theme = GameUiTheme.create()
	menu_toggle = SymbolButton.new(); menu_toggle.text = ""; menu_toggle.tooltip_text = "菜单"; menu_toggle.symbol_name = "gear"; menu_toggle.symbol_size = 24
	menu_toggle.size = Vector2(36,36); add_child(menu_toggle)
	menu_toggle.pressed.connect(func() -> void: set_menu_open(not menu.visible))
	make_label("交锋暂歇",Vector2(20,12),23,menu).symbol_name = "pause"
	menu_note = make_label("已暂停 · 调整妥当，再度交锋",Vector2(20,43),11,menu)
	menu_note.add_theme_color_override("font_color",Color.TRANSPARENT)
	var titles := ["继续游戏","角色外观","重新开始","对战设置","进入训练","地图与画面","电脑对战","操作设置","返回主菜单"]
	var keys := ["resume","wardrobe","restart","practice","training","map","cpu","layout","title"]
	for index in titles.size():
		var point := Vector2(20+(index%2)*192,78+floori(index/2.0)*40)
		if index == 8: point = Vector2(20,258)
		var item := make_button(titles[index],point,Vector2(376 if index == 8 else 184,34),menu)
		menu_actions[keys[index]] = item
		item.pressed.connect(func() -> void: activate_menu(keys[index]))
	menu_actions["title"].symbol_name = "exit"
	menu_actions["layout"].symbol_name = "gear"
	menu_first = menu_actions["resume"]
	message = make_label("", Vector2(136, 62), 13)
	message.size = Vector2(368, 26)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	create_layout_editor()
	collision_toggle.symbol_name = "controls"; cpu_swords_only_toggle.symbol_name = "gun"
	training_picker.symbol_name = "practice"; map_picker.symbol_name = "picture"; weather_toggle.symbol_name = "picture"
	collision_toggle.text = "碰撞与触控辅助"
	collision_toggle.position = Vector2(14,242)
	collision_toggle.add_theme_font_override("font",font)
	collision_toggle.add_theme_font_size_override("font_size",13)
	cpu_swords_only_toggle.text = "电脑禁枪"
	cpu_swords_only_toggle.position = Vector2(14,146)
	cpu_swords_only_toggle.add_theme_font_override("font",font)
	cpu_swords_only_toggle.add_theme_font_size_override("font_size",13)
	create_practice_settings()
	practice_panel.add_child(collision_toggle)
	practice_panel.add_child(cpu_swords_only_toggle)
	create_map_settings()
	wardrobe_panel.preferences_path = wardrobe_path
	wardrobe_panel.theme = GameUiTheme.create()
	add_child(wardrobe_panel)
	wardrobe_panel.back_requested.connect(func() -> void:
		set_menu_open(true)
		if not front_end: menu_first.grab_focus())
	load_combat_settings()
	cpu_swords_only_toggle.toggled.connect(func(value: bool) -> void: request_setting("swords",int(value)))
	lobby.position = Vector2(95, 95)
	lobby.size = Vector2(450, 175)
	add_child(lobby)
	lobby_status = make_label("同一 Wi-Fi：一方建房，另一方输入房主地址", Vector2(12, 12), 13, lobby)
	lobby_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby_status.size = Vector2(426, 36)
	address.position = Vector2(12, 51)
	address.size = Vector2(254, 34)
	address.placeholder_text = "房主 IPv4，例如 192.168.1.10"
	address.add_theme_font_override("font", font)
	address.add_theme_font_size_override("font_size", 14)
	lobby.add_child(address)
	var join_button := make_button("加入", Vector2(282, 51), Vector2(72, 34), lobby)
	join_button.pressed.connect(func() -> void: join_requested.emit(address.text.strip_edges()))
	host_button = make_button("创建房间", Vector2(12, 103), Vector2(110, 36), lobby)
	host_button.pressed.connect(func() -> void: host_requested.emit())
	var close_button := make_button("退出 / 关闭", Vector2(282, 103), Vector2(144, 36), lobby)
	close_button.pressed.connect(func() -> void: leave_requested.emit(); hide_lobby())
	lobby.hide()
	create_symbol_navigation()
	create_confirmation()
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE; hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size",12); hint.add_theme_color_override("font_color",GameUiTheme.PAPER)
	add_child(hint); hint.hide()
	if front_end:
		for item in [readout,message,menu_toggle]: item.hide()
		touch.set_input_enabled(false); touch.hide()
	resize_to_viewport()

func activate_menu(action: String) -> void:
	if action in ["restart","title","training","cpu"]:
		if action in ["training","cpu"] and network_role != "offline": return
		if action == "restart" and network_role == "client": return
		ask_confirmation(action,func() -> void: perform_menu_action(action))
		return
	perform_menu_action(action)

func perform_menu_action(action: String) -> void:
	match action:
		"resume": set_menu_open(false)
		"wardrobe": show_wardrobe()
		"practice": show_practice_settings()
		"map": show_map_settings()
		"layout": show_layout_editor()
		"training","cpu": set_menu_open(false); choose_mode.emit(action)
		"restart": set_menu_open(false); restart_requested.emit()
		"title": set_menu_open(false); title_requested.emit()

func resize_to_viewport() -> void:
	var size_value: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = safe_area_override if safe_area_override.has_area() else MobileSafeArea.for_viewport(get_viewport())
	fit_safe_screen(size_value,safe)

func fit_screen(size_value: Vector2) -> void:
	fit_safe_screen(size_value,Rect2(Vector2.ZERO,size_value))

func fit_safe_screen(size_value: Vector2,requested: Rect2) -> void:
	var safe: Rect2 = MobileSafeArea.clipped(size_value,requested)
	if size_value == viewport_extent and safe == safe_area: return
	viewport_extent = size_value; safe_area = safe
	var fitted: Dictionary = MobileSafeArea.layout(size_value,safe)
	if transform != fitted["transform"]: touch.reset_controls()
	transform = fitted["transform"]
	var factor: float = transform.get_scale().x
	backdrop.position = -transform.origin/factor
	backdrop.size = size_value/factor
	size_value = fitted["extent"]
	screen_size = size_value
	touch.set_screen_size(size_value)
	readout.fit(size_value)
	menu.position = Vector2.ZERO; menu.size = size_value
	menu_toggle.position = Vector2(size_value.x-48,6)
	practice_panel.position.x = (size_value.x-practice_panel.size.x)/2
	map_panel.position.x = (size_value.x-map_panel.size.x)/2
	wardrobe_panel.fit_viewport(size_value)
	message.position.x = size_value.x/2-184
	lobby.position.x = (size_value.x-lobby.size.x)/2
	if layout_panel.visible: layout_panel.position.x = size_value.x-316 if editing_foot else 16
	fit_symbol_layout(size_value)

func _process(delta: float) -> void:
	resize_to_viewport()
	var modal: bool = menu.visible or lobby.visible or practice_panel.visible or map_panel.visible or layout_panel.visible or wardrobe_panel.visible
	backdrop.visible = modal and not front_end
	readout.visible = not front_end and not modal
	menu_toggle.visible = not front_end and not modal
	if message.text != event_text: event_text = message.text; event_age = 0
	else: event_age += delta
	message.visible = not front_end and not modal and not message.text.is_empty() and (persistent_event or event_age < 2.2)
	settings_navigation.visible = practice_panel.visible or map_panel.visible or layout_panel.visible
	hint_left = maxf(0,hint_left-delta); hint.visible = hint_left > 0

func notify_event(text: String) -> void:
	message.text = text; event_text = text; event_age = 0.0

func make_label(text: String, where: Vector2, size: int, parent: Node = self) -> SymbolLabel:
	var item := SymbolLabel.new()
	item.text = text
	item.position = where
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_font_override("font", font)
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color",Color("e9dfce"))
	item.add_theme_color_override("font_shadow_color",Color(0,0,0,0.8))
	item.add_theme_constant_override("shadow_offset_x",1)
	item.add_theme_constant_override("shadow_offset_y",1)
	parent.add_child(item)
	return item

func load_combat_settings() -> void:
	var config := ConfigFile.new()
	config.load(settings_path)
	cpu_swords_only_toggle.set_pressed_no_signal(bool(config.get_value("cpu","swords_only",false)))
	difficulty_picker.select(CpuDifficulty.valid_level(config.get_value("cpu","difficulty",1)))
	training_picker.select(TrainingInput.valid_pattern(config.get_value("training","pattern",0)))
	preferred_map_id = MapCatalog.valid_id(config.get_value("arena","map","field_day"))
	map_picker.select(MapCatalog.index_of(preferred_map_id))
	var enhanced: Variant = config.get_value("arena","enhanced",true)
	weather_toggle.set_pressed_no_signal(enhanced if enhanced is bool else true)
	UiSymbols.motion_enabled = bool(config.get_value("ui","motion",true))
	committed_difficulty = difficulty_picker.selected; committed_training = training_picker.selected; committed_swords = cpu_swords_only_toggle.button_pressed
	refresh_practice_description()

func save_combat_settings() -> Error:
	var config := ConfigFile.new()
	config.load(settings_path)
	config.set_value("cpu","swords_only",cpu_swords_only_toggle.button_pressed)
	config.set_value("cpu","difficulty",difficulty_picker.selected)
	config.set_value("training","pattern",training_picker.selected)
	config.set_value("arena","map",preferred_map_id)
	config.set_value("arena","enhanced",weather_toggle.button_pressed)
	config.set_value("ui","motion",UiSymbols.motion_enabled)
	return config.save(settings_path)

func create_practice_settings() -> void:
	practice_panel.position = Vector2(160,18)
	practice_panel.size = Vector2(320,324)
	add_child(practice_panel)
	make_label("训练陪练",Vector2(14,12),14,practice_panel).hide()
	make_label("电脑难度 · 默认普通",Vector2(14,80),14,practice_panel).hide()
	for picker in [training_picker,difficulty_picker]:
		picker.position = Vector2(14,34 if picker == training_picker else 102)
		picker.size = Vector2(292,34)
		picker.add_theme_font_override("font",font)
		picker.add_theme_font_size_override("font_size",14)
		practice_panel.add_child(picker)
	for title in TrainingInput.NAMES: training_picker.add_item(title)
	for title in CpuDifficulty.NAMES: difficulty_picker.add_item(title)
	practice_description = make_label("",Vector2(14,174),11,practice_panel)
	practice_description.symbol_name = "info"
	practice_description.size = Vector2(292,64)
	practice_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	training_picker.item_selected.connect(func(index: int) -> void: request_setting("training",index))
	difficulty_picker.item_selected.connect(func(index: int) -> void: request_setting("difficulty",index))
	var credits := make_button("资源署名",Vector2(14,280),Vector2(140,30),practice_panel)
	credits.pressed.connect(show_credits)
	var done := make_button("返回菜单",Vector2(166,280),Vector2(140,30),practice_panel)
	done.pressed.connect(func() -> void: set_menu_open(true))
	practice_panel.hide()

func create_map_settings() -> void:
	map_panel.position = Vector2(160,48); map_panel.size = Vector2(320,264)
	add_child(map_panel)
	make_label("地图 / 画面",Vector2(16,14),16,map_panel).hide()
	map_picker.position = Vector2(16,48); map_picker.size = Vector2(288,36)
	map_picker.add_theme_font_override("font",font); map_picker.add_theme_font_size_override("font_size",14)
	map_panel.add_child(map_picker)
	for entry in MapCatalog.entries: map_picker.add_item(entry["title"])
	map_picker.item_selected.connect(func(index: int) -> void:
		if map_is_remote: return
		preferred_map_id = MapCatalog.entries[index]["id"]
		map_changed.emit(index)
		if save_combat_settings() != OK: map_description.text = "设置保存失败，请重试。\n当前选择尚未保存。"
		else: set_map_authority(map_is_remote))
	weather_toggle.text = "动态光影与天气"
	weather_toggle.position = Vector2(16,100)
	weather_toggle.add_theme_font_override("font",font); weather_toggle.add_theme_font_size_override("font_size",14)
	map_panel.add_child(weather_toggle)
	weather_toggle.toggled.connect(func(_value: bool) -> void:
		if save_combat_settings() != OK: map_description.text = "设置保存失败，请重试。\n当前选择尚未保存。"
		else: set_map_authority(map_is_remote))
	map_description = make_label("",Vector2(16,142),12,map_panel)
	map_description.symbol_name = "info"
	map_description.size = Vector2(288,26); map_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var done := make_button("返回菜单",Vector2(16,218),Vector2(288,32),map_panel)
	done.pressed.connect(func() -> void: set_menu_open(true))
	set_map_authority(false); map_panel.hide()

func set_map_authority(remote: bool,index: int = -1) -> void:
	map_is_remote = remote; map_picker.disabled = remote
	map_picker.select(index if remote and index >= 0 else MapCatalog.index_of(preferred_map_id))
	map_description.text = "联机地图由房主选择。\n画面开关只影响本机。" if remote else "阵亡后下一局随机换图。\n手选立即切换；画面开关只影响显示。"

func show_map_settings() -> void:
	if not enter_settings("map"): return
	wardrobe_panel.hide()
	menu.hide(); practice_panel.hide(); message.hide()
	touch.reset_controls(); touch.set_input_enabled(false); touch.hide()
	map_panel.show()
	if map_picker.disabled: weather_toggle.grab_focus()
	else: map_picker.grab_focus()

func refresh_practice_description() -> void:
	practice_description.text = "训练：%s\n电脑：%s\n修改当前模式选项会重新开局。"%[
		TrainingInput.DESCRIPTIONS[training_picker.selected],CpuDifficulty.DESCRIPTIONS[difficulty_picker.selected]]

func show_practice_settings() -> void:
	if not enter_settings("practice"): return
	wardrobe_panel.hide()
	menu.hide(); message.hide()
	touch.reset_controls(); touch.set_input_enabled(false); touch.hide()
	practice_panel.show()
	training_picker.grab_focus()

func make_button(text: String, where: Vector2, dimensions: Vector2, parent: Node = self) -> SymbolButton:
	var item := SymbolButton.new()
	item.text = text
	item.position = where
	item.size = dimensions
	item.add_theme_font_override("font", font)
	item.add_theme_font_size_override("font_size", 14)
	item.add_theme_color_override("font_color",Color("e9dfce"))
	item.add_theme_color_override("font_hover_color",Color("fff0d4"))
	item.add_theme_color_override("font_pressed_color",Color("fff0d4"))
	item.add_theme_stylebox_override("normal",surface_style(Color("20282a"),Color("5d5547")))
	item.add_theme_stylebox_override("hover",surface_style(Color("303a3b"),Color("a28b65")))
	item.add_theme_stylebox_override("pressed",surface_style(Color("55432f"),Color("d1af77")))
	item.add_theme_stylebox_override("focus",surface_style(Color(0,0,0,0),Color("d1af77")))
	parent.add_child(item)
	item.hint_requested.connect(show_hint)
	return item

func surface_style(background: Color,border: Color) -> StyleBoxFlat:
	return GameUiTheme.surface(background,border)

func set_menu_open(open: bool) -> void:
	if confirmation.visible:
		cancel_confirmation()
		return
	settings_navigation.hide()
	wardrobe_panel.hide()
	map_panel.hide()
	practice_panel.hide()
	if layout_panel.visible:
		close_layout_editor()
		if layout_panel.visible: return
	if front_end:
		menu.hide(); message.hide(); touch.hide(); touch.set_input_enabled(false)
		if open: front_end_back_requested.emit()
		return
	menu.visible = open
	message.visible = not open
	if open:
		touch.reset_controls()
		touch.hide()
		menu_note.text = "联机对局继续进行 · 注意对手" if mode_title.text.begins_with("局域网") else "已暂停 · 调整妥当，再度交锋"
		menu_note.symbol_name = "lan" if network_role != "offline" else "pause"
		for key in ["resume","restart","wardrobe","layout","title"]: menu_actions[key].animate_entrance(["resume","restart","wardrobe","layout","title"].find(key)*.022)
		menu_first.grab_focus()
	elif not lobby.visible:
		touch.show()

func create_layout_editor() -> void:
	layout_panel.position = Vector2(16, 70)
	layout_panel.size = Vector2(300, 280)
	add_child(layout_panel)
	layout_heading = make_label("刀区灵敏度", Vector2(16, 12), 13, layout_panel)
	for index in 2:
		var tab := make_button("刀区" if index == 0 else "移动",Vector2(176+index*60,8),Vector2(52,26),layout_panel)
		tab.pressed.connect(func() -> void: select_layout(index == 1))
	var titles: Array[String] = ["滑动灵敏度", "", "", ""]
	var limits: Array[Vector2] = [Vector2(70, 130), Vector2(340, 560), Vector2(150, 310), Vector2(56, 130)]
	for index in 4:
		var label := make_label(titles[index], Vector2(16, 44 + index * 48), 13, layout_panel)
		layout_labels.append(label)
		var slider := HSlider.new()
		slider.position = Vector2(16, 65 + index * 48)
		slider.size = Vector2(268, 22)
		slider.min_value = limits[index].x
		slider.max_value = limits[index].y
		slider.step = 1
		layout_panel.add_child(slider)
		layout_sliders.append(slider)
		slider.value_changed.connect(func(_value: float) -> void: update_layout_preview())
	var guide := make_label("左屏：滑动走位 · 下滑斩 / 按住防守\n后方双击后撤\n\n右屏：滑动选刀 · 松手斩\n射击：空弹点击换弹\n键盘 R / 手柄 Y：提前换弹",Vector2(16,102),12,layout_panel)
	guide.symbol_name = "info"; guide.size = Vector2(268,70)
	var reset := make_button("恢复默认", Vector2(16, 244), Vector2(120, 28), layout_panel)
	reset.pressed.connect(func() -> void:
		if editing_foot: touch.configure_foot(1.0,CombatTuning.FOOT_CENTER)
		else: touch.gesture.sensitivity = 1.0
		refresh_layout_editor())
	var done := make_button("保存 / 返回", Vector2(164, 244), Vector2(120, 28), layout_panel)
	done.pressed.connect(close_layout_editor)
	layout_panel.hide()

func show_layout_editor() -> void:
	if not enter_settings("layout"): return
	wardrobe_panel.hide()
	menu.hide()
	message.hide()
	touch.reset_controls()
	touch.set_input_enabled(false)
	touch.hide()
	layout_panel.show()
	select_layout(false)
	layout_sliders[0].grab_focus()

func select_layout(foot: bool) -> void:
	editing_foot = foot
	layout_panel.position = Vector2.ZERO
	layout_heading.text = "左屏滑动灵敏度" if foot else "刀区灵敏度"
	var limits: Array[Vector2] = []
	limits.assign([Vector2(70,130),Vector2(80,220),Vector2(220,320),Vector2(44,72)] if foot else [Vector2(70,130),Vector2(340,560),Vector2(150,310),Vector2(56,130)])
	for index in 4:
		layout_sliders[index].set_block_signals(true)
		layout_sliders[index].min_value = limits[index].x
		layout_sliders[index].max_value = limits[index].y
		layout_sliders[index].set_block_signals(false)
	refresh_layout_editor()

func refresh_layout_editor() -> void:
	var values: Array[float] = []
	values.assign([touch.foot.layout_scale*100,touch.foot.center.x,touch.foot.center.y-touch.screen_extra.y,touch.foot.travel] if editing_foot else [touch.gesture.sensitivity * 100, 470.0, 230.0, 100.0])
	var titles: Array[String] = []
	titles.assign(["滑动灵敏度","","",""] if editing_foot else ["滑动灵敏度", "", "", ""])
	for index in 4:
		layout_sliders[index].visible = index == 0
		layout_labels[index].visible = index == 0
		layout_sliders[index].set_value_no_signal(values[index])
		layout_labels[index].text = "%s  %d%s" % [titles[index], int(values[index]), "%" if index == 0 else ""]

func update_layout_preview() -> void:
	if editing_foot: touch.configure_foot(float(layout_sliders[0].value)/100,Vector2(layout_sliders[1].value,layout_sliders[2].value),layout_sliders[3].value)
	else: touch.gesture.sensitivity = float(layout_sliders[0].value)/100
	refresh_layout_editor()

func close_layout_editor() -> void:
	var saved: Error = touch.save_layout(layout_save_path)
	if saved == OK: saved = touch.save_foot_layout(foot_save_path)
	if saved != OK:
		layout_heading.text = "保存失败，请重试"
		return
	layout_panel.hide()
	if front_end:
		touch.reset_controls(); touch.set_input_enabled(false); touch.hide()
		front_end_back_requested.emit()
		return
	touch.set_input_enabled(true)
	touch.reset_controls()
	message.show()
	if not lobby.visible: touch.show()

func show_lobby() -> void:
	set_menu_open(false)
	touch.reset_controls()
	lobby.show()
	touch.hide()
	host_button.grab_focus()

func hide_lobby() -> void:
	lobby.hide()
	set_menu_open(false)
	touch.show()

func update_status(actors: Array[Fighter], rounds: RoundState, mode: String, local_player: int = 0) -> void:
	current_mode = mode
	readout.update_fighters(actors,rounds,mode,local_player)
	var state: CombatState = actors[local_player].combat
	touch.firearm_ammo = state.ammo
	touch.firearm_reloading = state.phase == "reload"
	touch.firearm_reload_left = state.remaining if state.phase == "reload" else 0.0
	touch.firearm_icon = FirearmIcon.texture(actors[local_player].appearance_id)
	mode_title.text = {"training": "训练", "cpu": "电脑对战", "lan": "局域网"}.get(mode, "等待连接")
	if mode == "cpu" and cpu_swords_only_toggle.button_pressed: mode_title.text = "电脑 · 纯刀剑"
	if mode == "cpu": mode_title.text += " · "+CpuDifficulty.NAMES[difficulty_picker.selected]
	if mode == "training" and training_picker.selected > 0: mode_title.text = "训练 · "+TrainingInput.NAMES[training_picker.selected]
	persistent_event = rounds.opening_left > 0 or not rounds.message.is_empty()
	if rounds.opening_left > 0:
		message.text = "双方拔刀 · 准备"
	elif not rounds.message.is_empty():
		message.text = rounds.message
		if rounds.can_continue([actors[0].combat.health,actors[1].combat.health]): message.text += " · 余%d秒可继续斩击" % ceili(rounds.intermission)

func actor_status(actor: Fighter) -> String:
	var state: String = "完好" if actor.combat.health == 2 else ("受伤" if actor.combat.health == 1 else "倒下")
	return "%s  %d/6" % [state, actor.combat.ammo]

func show_credits() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "项目与资源许可"
	var art_notice: String = "First Cut基底：Drasnus，非MIT；APK按发布者确认的分发授权提供。" if ReferenceArt.available() else "当前使用MIT官方示例回退；未包含First Cut基底素材。"
	dialog.dialog_text = "原创代码 / UI / 合成音效：ranran486，MIT\n"+art_notice+"\nGodot Engine / 官方示例：MIT\n触控代码改编：Marco Fazio，MIT\n测试工具：GUT9.7.1，MIT（仅开发）\n完整许可见随包THIRD_PARTY_NOTICES与ASSET_LICENSES。"
	dialog.add_theme_font_override("font", font)
	add_child(dialog)
	dialog.popup_centered(Vector2i(530, 180))
	dialog.confirmed.connect(func() -> void: dialog.queue_free())
	dialog.canceled.connect(func() -> void: dialog.queue_free())

func show_hint(value: String) -> void:
	hint.text = value; hint_left = 2.0; hint.show()

func create_symbol_navigation() -> void:
	add_child(settings_navigation)
	for index in 4:
		var key: String = ["layout","practice","map","about"][index]
		var item := make_button(["操作设置","对战设置","地图与画面","关于"][index],Vector2(16,70+index*52),Vector2(44,44),settings_navigation)
		item.symbol_name = ["controls","sword","picture","info"][index]
		settings_buttons[key] = item
		item.pressed.connect(func() -> void:
			match key:
				"layout": show_layout_editor()
				"practice": show_practice_settings()
				"map": show_map_settings()
				"about": show_credits()
		)
	settings_navigation.hide()
	# Old action references remain valid shortcuts to a single settings data source.
	for key in ["practice","training","map","cpu"]:
		var item: Button = menu_actions[key]
		item.reparent(practice_panel); item.position = Vector2(14,280)
		item.visible = key in ["training","cpu"]
		if key == "training": item.position = Vector2(74,280); item.size = Vector2(44,36)
		if front_end and key in ["training","cpu"]: item.hide()
		if key == "cpu": item.position = Vector2(14,280); item.size = Vector2(44,36)
	# Credits belong under About, leaving room for mode symbols and the return key.
	for child in practice_panel.get_children():
		if child is Button and child.text == "资源署名": child.hide()
	collision_toggle.reparent(layout_panel)
	collision_toggle.position = Vector2(16,200); collision_toggle.size = Vector2(268,36)
	weather_toggle.size = Vector2(288,36); cpu_swords_only_toggle.size = Vector2(292,36)
	var motion := SymbolToggle.new(); motion.text = "界面动画"; motion.symbol_name = "pause"
	motion.position = Vector2(16,174); motion.size = Vector2(288,36)
	motion.set_pressed_no_signal(UiSymbols.motion_enabled); map_panel.add_child(motion)
	motion.toggled.connect(func(value: bool) -> void:
		UiSymbols.motion_enabled = value
		if save_combat_settings() != OK: map_description.text = "保存失败，请重试")

func fit_symbol_layout(value: Vector2) -> void:
	var keys := ["resume","restart","wardrobe","layout","title"]
	for index in keys.size():
		var item: SymbolButton = menu_actions[keys[index]]
		item.position = Vector2(value.x/2-208+index*88,value.y/2-32); item.size = Vector2(64,64)
		item.symbol_size = 42
	for child in menu.get_children():
		if child is Label: child.hide()
	menu_note.show(); menu_note.position = Vector2(value.x/2-12,16); menu_note.size = Vector2(24,24)
	for pair in [[practice_panel,Vector2(320,324)],[map_panel,Vector2(320,264)],[layout_panel,Vector2(300,280)],[lobby,Vector2(450,175)]]:
		var panel: Panel = pair[0]; var base: Vector2 = pair[1]
		panel.position = Vector2.ZERO; panel.size = value
		var offset: Vector2 = Vector2((value.x-base.x)/2+24,(value.y-base.y)/2)
		for child in panel.get_children():
			if child is Control:
				if not child.has_meta("symbol_original_position"): child.set_meta("symbol_original_position",child.position)
				child.position = child.get_meta("symbol_original_position")+offset
	settings_navigation.position = Vector2.ZERO; settings_navigation.size = Vector2(64,value.y)
	confirmation.position = Vector2.ZERO; confirmation.size = value
	if confirmation_accept != null:
		confirmation_cancel.position = Vector2(value.x/2-100,value.y/2-32)
		confirmation_accept.position = Vector2(value.x/2+36,value.y/2-32)
		confirmation_note.position = Vector2(32,value.y/2+50); confirmation_note.size = Vector2(value.x-64,55)
	hint.position = Vector2(20,value.y-28); hint.size = Vector2(value.x-40,22)

func enter_settings(key: String) -> bool:
	if layout_panel.visible and key != "layout":
		if touch.save_layout(layout_save_path) != OK or touch.save_foot_layout(foot_save_path) != OK:
			layout_heading.text = "保存失败，请重试"; return false
	hint_left = 0
	for pair in [[layout_panel,"layout"],[practice_panel,"practice"],[map_panel,"map"]]: pair[0].visible = pair[1] == key
	for item in settings_buttons: settings_buttons[item].selected = item == key; settings_buttons[item].queue_redraw()
	settings_navigation.show()
	for child in settings_buttons.values(): child.animate_entrance()
	if page_transition != null and page_transition.is_valid(): page_transition.kill()
	for panel in [layout_panel,practice_panel,map_panel]: panel.modulate.a = 1
	if UiSymbols.motion_enabled:
		var panel: Control = {"layout":layout_panel,"practice":practice_panel,"map":map_panel}[key]
		panel.modulate.a = 0
		page_transition = create_tween(); page_transition.tween_property(panel,"modulate:a",1.0,.18)
	return true

func create_confirmation() -> void:
	confirmation.add_theme_stylebox_override("panel",surface_style(Color("101719"),Color.TRANSPARENT))
	confirmation.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(confirmation)
	confirmation_cancel = make_button("取消",Vector2.ZERO,Vector2(64,64),confirmation)
	confirmation_accept = make_button("确认",Vector2.ZERO,Vector2(64,64),confirmation)
	confirmation_cancel.pressed.connect(cancel_confirmation)
	confirmation_accept.pressed.connect(confirm_action)
	confirmation_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	confirmation_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirmation_note.add_theme_font_size_override("font_size",13); confirmation.add_child(confirmation_note)
	confirmation.hide()
	for pair in [[confirmation_accept,confirmation_cancel],[confirmation_cancel,confirmation_accept]]:
		pair[0].focus_next = pair[0].get_path_to(pair[1]); pair[0].focus_previous = pair[0].focus_next
		for direction in ["left","right","top","bottom"]: pair[0].set("focus_neighbor_"+direction,pair[0].get_path_to(pair[1]))

func ask_confirmation(action: String,callback: Callable) -> void:
	confirmation_focus = get_viewport().gui_get_focus_owner()
	confirmation_action = callback
	confirmation_note.text = {"restart":"重新开始当前对局？","title":"结束对局并返回主菜单？\n房主离开将关闭房间，双方断开。","cpu":"切换电脑对战并重新开始？","training":"进入训练并重新开始？","settings":"应用设置并重新开始当前对局？"}.get(action,"确认此操作？")
	touch.reset_controls(); touch.hide()
	confirmation.show(); confirmation.move_to_front(); confirmation_cancel.grab_focus()

func cancel_confirmation() -> void:
	confirmation_action = Callable(); pending_choice.clear(); confirmation.hide()
	if is_instance_valid(confirmation_focus) and confirmation_focus.is_visible_in_tree(): confirmation_focus.grab_focus()

func confirm_action() -> void:
	var callback: Callable = confirmation_action
	confirmation_action = Callable(); confirmation.hide()
	if callback.is_valid(): callback.call()
	pending_choice.clear()

func show_wardrobe() -> void:
	set_menu_open(false)
	lobby.hide(); map_panel.hide(); practice_panel.hide(); layout_panel.hide(); message.hide()
	touch.reset_controls(); touch.set_input_enabled(false); touch.hide()
	wardrobe_panel.show(); wardrobe_panel.actor_picker.grab_focus()

func set_network_context(role: String) -> void:
	network_role = role
	menu_actions["restart"].set_authorized(role != "client")
	for key in ["training","cpu"]: menu_actions[key].set_authorized(role == "offline")
	for item in [training_picker,difficulty_picker,cpu_swords_only_toggle]: item.disabled = role != "offline"

func restore_committed_choices() -> void:
	difficulty_picker.select(committed_difficulty); training_picker.select(committed_training)
	cpu_swords_only_toggle.set_pressed_no_signal(committed_swords)

func request_setting(key: String,value: int) -> void:
	if network_role != "offline": restore_committed_choices(); return
	var old: int = committed_difficulty if key == "difficulty" else (committed_training if key == "training" else int(committed_swords))
	if old == value: return
	var resets: bool = (current_mode == "cpu" and key in ["difficulty","swords"]) or (current_mode == "training" and key == "training")
	if resets and practice_panel.visible and not front_end:
		restore_committed_choices()
		pending_choice = {"key":key,"value":value}
		ask_confirmation("settings",func() -> void: apply_setting(key,value))
	else: apply_setting(key,value)

func apply_setting(key: String,value: int) -> void:
	if network_role != "offline": restore_committed_choices(); return
	match key:
		"difficulty": difficulty_picker.select(value)
		"training": training_picker.select(value)
		"swords": cpu_swords_only_toggle.set_pressed_no_signal(bool(value))
	if save_combat_settings() != OK:
		restore_committed_choices(); practice_description.text = "设置保存失败，请重试"; return
	committed_difficulty = difficulty_picker.selected; committed_training = training_picker.selected; committed_swords = cpu_swords_only_toggle.button_pressed
	refresh_practice_description()
	match key:
		"difficulty": difficulty_applied.emit(value)
		"training": training_applied.emit(value)
		"swords": swords_only_applied.emit(bool(value))
