extends Control

signal action_requested(action: String)

var page: String = "home"
var buttons: Dictionary = {}
var pool: Array[Button] = []
var actions: Array[String] = []
var title := Label.new()
var subtitle := Label.new()
var footer := Label.new()
var loading := SymbolLabel.new()
var rule := ColorRect.new()
var background := TextureRect.new()
var shade := ColorRect.new()
var extent := Vector2(640,360)
var viewport_extent := Vector2.ZERO
var safe_area := Rect2()
var safe_area_override := Rect2()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	background.texture = ReferenceArt.texture("bg_arenasunset")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	shade.color = Color(0.025,0.035,0.04,0.72); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(shade)
	var font := SystemFont.new()
	for label in [title,subtitle,footer,loading]:
		label.add_theme_font_override("font",font)
		label.add_theme_color_override("font_color",Color("e9dfce"))
		label.add_theme_color_override("font_shadow_color",Color(0,0,0,.8))
		label.add_theme_constant_override("shadow_offset_y",2)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(label)
	title.add_theme_font_size_override("font_size",40)
	subtitle.add_theme_font_size_override("font_size",10)
	subtitle.add_theme_color_override("font_color",Color("b6a283"))
	footer.add_theme_font_size_override("font_size",10)
	footer.add_theme_color_override("font_color",Color("aa9b87"))
	footer.text = "v"+str(ProjectSettings.get_setting("application/config/version",""))
	loading.add_theme_font_size_override("font_size",16)
	rule.color = Color("8e7753"); rule.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(rule)
	for index in 5:
		var button := SymbolButton.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_override("font",font)
		button.add_theme_font_size_override("font_size",17)
		button.add_theme_color_override("font_color",Color("d6cbb7"))
		button.add_theme_color_override("font_hover_color",Color("fff0cf"))
		button.add_theme_color_override("font_focus_color",Color("fff0cf"))
		for state in ["normal","hover","pressed","focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0,0,0,0) if state == "normal" else Color(0.57,0.43,0.24,0.16)
			style.content_margin_left = 14
			if state != "normal": style.border_width_left = 2; style.border_color = Color("c4a471")
			button.add_theme_stylebox_override(state,style)
		button.pressed.connect(func() -> void: action_requested.emit(actions[index]))
		add_child(button); pool.append(button)
	show_page("home")
	refresh_safe_area()
	get_viewport().size_changed.connect(refresh_safe_area)

func refresh_safe_area() -> void:
	var view_size: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = safe_area_override if safe_area_override.has_area() else MobileSafeArea.for_viewport(get_viewport())
	if view_size != viewport_extent or MobileSafeArea.clipped(view_size,safe) != safe_area:
		fit_safe_viewport(view_size,safe)

func _process(_delta: float) -> void:
	refresh_safe_area()

func show_page(value: String) -> void:
	page = value; show(); loading.hide(); buttons.clear()
	title.hide(); subtitle.hide(); rule.hide()
	var labels: Array[String] = []
	if page == "options":
		actions.assign(["practice","map","layout","back"])
		labels.assign(["对战选项","地图与画面","操作设置","返回"])
		title.text = "选项"; subtitle.text = "对战  /  画面  /  操作"
	else:
		actions.assign(["cpu","training","lan","wardrobe","options"])
		labels.assign(["开始游戏","训练","局域网","角色外观","选项"])
		title.text = "刃与硝烟"; subtitle.text = "B L A D E  &  G U N P O W D E R"
	for index in pool.size():
		var button: Button = pool[index]
		button.visible = index < actions.size(); button.disabled = false
		if button.visible:
			button.text = labels[index]; button.tooltip_text = labels[index]
			button.symbol_name = {"cpu":"sword","training":"practice","lan":"lan","wardrobe":"wardrobe","options":"gear","practice":"difficulty","map":"picture","layout":"controls","back":"back"}[actions[index]]
			button.symbol_size = 42; button.animate_entrance(index*.022)
			buttons[actions[index]] = button
	for index in actions.size():
		pool[index].focus_neighbor_top = pool[index].get_path_to(pool[posmod(index-1,actions.size())])
		pool[index].focus_neighbor_bottom = pool[index].get_path_to(pool[(index+1)%actions.size()])
	for index in actions.size():
		pool[index].focus_neighbor_left = pool[index].focus_neighbor_top
		pool[index].focus_neighbor_right = pool[index].focus_neighbor_bottom
	fit_safe_viewport(viewport_extent if viewport_extent.x > 0 else Vector2(640,360),safe_area)
	pool[0].grab_focus()

func show_loading() -> void:
	for button in pool: button.hide(); button.disabled = true
	loading.text = "准备中……"; loading.show()

func show_backdrop() -> void:
	show()
	for item in [title,subtitle,rule,loading]: item.hide()
	for button in pool: button.hide()

func fit_viewport(value: Vector2) -> void:
	fit_safe_viewport(value,Rect2(Vector2.ZERO,value))

func fit_safe_viewport(value: Vector2,requested: Rect2) -> void:
	viewport_extent = value
	var fitted: Dictionary = MobileSafeArea.layout(value,requested)
	safe_area = fitted["safe"]
	var placement: Transform2D = fitted["transform"]
	position = placement.origin; scale = placement.get_scale()
	background.position = -position/scale; shade.position = background.position
	background.size = value/scale; shade.size = background.size
	value = fitted["extent"]
	extent = value; size = value
	var x: float = maxf(24,(value.x-640)/2+72)
	var y: float = maxf(8,(value.y-360)/2)
	title.position = Vector2(x,y+34); title.size = Vector2(360,60)
	subtitle.position = Vector2(x+2,y+96); subtitle.size = Vector2(340,18)
	rule.position = Vector2(x+2,y+124); rule.size = Vector2(214,1)
	for index in pool.size():
		pool[index].position = Vector2(value.x/2-(actions.size()*88-24)/2+index*88,value.y/2-32); pool[index].size = Vector2(64,64)
	loading.position = value/2-Vector2(16,16); loading.size = Vector2(32,32); loading.symbol_name = "reload"
	footer.position = Vector2(value.x-96,value.y-24); footer.size = Vector2(80,16)
