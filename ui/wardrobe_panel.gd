class_name WardrobePanel
extends Panel

signal appearance_changed(actor: int,id: String)
signal back_requested()
var preferences_path: String = "user://appearance.cfg"
var appearance_ids: Array = ["current","current"]
var actor_picker := SymbolChoice.new()
var head_picker := SymbolChoice.new()
var sleeve_picker := SymbolChoice.new()
var pants_picker := SymbolChoice.new()
var original_picker := SymbolChoice.new()
var back_button := SymbolButton.new()
var reset_button := SymbolButton.new()
var scope_label := SymbolLabel.new()
var native_controls := Control.new()
var concept_controls := Control.new()
var concept_label := SymbolLabel.new()
var concept_image := TextureRect.new()
var preview: Fighter

func _ready() -> void:
	size = Vector2(608,328)
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color.TRANSPARENT; surface.set_border_width_all(0)
	add_theme_stylebox_override("panel",surface)
	scope_label.symbol_name = "info"
	scope_label.text = "换装 · 本机左右角色显示（联机不传送）"
	scope_label.position = Vector2(16,10); scope_label.add_theme_font_size_override("font_size",14); add_child(scope_label)
	for index in 2:
		var tab := SymbolButton.new(); tab.text = ["装束试穿","概念参考"][index]
		tab.position = Vector2(16+index*130,38); tab.size = Vector2(122,28); add_child(tab)
		tab.pressed.connect(func() -> void: select_tab(index))
	add_child(native_controls); add_child(concept_controls)
	for picker in [actor_picker,original_picker,head_picker,sleeve_picker,pants_picker]:
		picker.symbol_name = "wardrobe"
		native_controls.add_child(picker); picker.size = Vector2(250,34)
	head_picker.symbol_name = "head"; sleeve_picker.symbol_name = "torso"; pants_picker.symbol_name = "legs"
	reset_button.symbol_name = "restart"
	actor_picker.position = Vector2(20,76); original_picker.position = Vector2(20,116)
	head_picker.position = Vector2(20,156); sleeve_picker.position = Vector2(20,196); pants_picker.position = Vector2(20,236)
	original_picker.add_item("默认棕色装束" if WardrobeArt.public_only() else "原作部件组合")
	for title in WardrobeArt.ORIGINAL_TITLES: original_picker.add_item(title)
	original_picker.item_selected.connect(func(index: int) -> void:
		if index > 0: set_appearance(actor_picker.selected,WardrobeArt.ORIGINAL_IDS[index-1])
		elif WardrobeArt.public_only(): set_appearance(actor_picker.selected,"current")
		else: set_appearance(actor_picker.selected,"fc_%d_%d_%d"%[head_picker.selected,sleeve_picker.selected,pants_picker.selected]))
	for title in ["本机左角色","本机右角色"]: actor_picker.add_item(title)
	for title in ["头部 · 短发","头部 · 浅斗笠","头部 · 深斗笠","头部 · 束发","头部 · 披发"]: head_picker.add_item(title)
	for title in ["上衣 · 长袖","上衣 · 短袖"]: sleeve_picker.add_item(title)
	for title in ["下装 · 布袴","下装 · 深色袴"]: pants_picker.add_item(title)
	actor_picker.item_selected.connect(func(_index: int) -> void: sync_selection())
	for picker in [head_picker,sleeve_picker,pants_picker]: picker.item_selected.connect(func(_index: int) -> void: set_appearance(actor_picker.selected,"fc_%d_%d_%d"%[head_picker.selected,sleeve_picker.selected,pants_picker.selected]))
	reset_button.text = "恢复当前角色默认"; reset_button.position = Vector2(20,278); reset_button.size = Vector2(250,28); native_controls.add_child(reset_button)
	reset_button.pressed.connect(func() -> void: set_appearance(actor_picker.selected,"current"))
	preview = Fighter.new(); preview.position = Vector2(440,260); native_controls.add_child(preview)
	preview.collision_layer = 0; preview.collision_mask = 0
	preview.opening_clock = -1; preview.combat.phase = "idle"; preview.refresh_view(0)
	var preview_label := SymbolLabel.new(); preview_label.text = "实际角色预览"; preview_label.position = Vector2(380,270); native_controls.add_child(preview_label)
	var random_note := SymbolLabel.new(); random_note.text = "阵亡后AI随机换装\n手选偏好仍独立保存"; random_note.position = Vector2(334,82)
	random_note.add_theme_font_size_override("font_size",12); native_controls.add_child(random_note)
	concept_image.position = Vector2(16,76); concept_image.size = Vector2(576,200)
	concept_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; concept_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	concept_image.texture = load("res://assets/art/cosmetic_concepts.png"); concept_controls.add_child(concept_image)
	concept_label.text = "概念对照 · 五套像素适配请到装束试穿"; concept_label.position = Vector2(16,280); concept_controls.add_child(concept_label)
	back_button.text = "返回菜单"; back_button.position = Vector2(474,294); back_button.size = Vector2(118,28); add_child(back_button)
	back_button.pressed.connect(func() -> void: back_requested.emit())
	if WardrobeArt.public_only():
		for picker in [head_picker,sleeve_picker,pants_picker]: picker.hide()
		concept_label.text = "六套装束 · 默认棕色 / 五个原创主题"
	select_tab(0); fit_viewport(Vector2(640,360)); load_preferences(); hide()

func fit_viewport(viewport_size: Vector2) -> void:
	position = Vector2.ZERO; size = viewport_size
	var offset: Vector2 = (viewport_size-Vector2(608,328))*.5
	for child in get_children():
		if child is Control:
			if not child.has_meta("symbol_original_position"): child.set_meta("symbol_original_position",child.position)
			child.position = child.get_meta("symbol_original_position")+offset

func select_tab(index: int) -> void:
	native_controls.visible = index == 0; concept_controls.visible = index == 1

func sync_selection() -> void:
	var id: String = appearance_ids[actor_picker.selected]
	var parts: PackedStringArray = id.split("_")
	original_picker.select(WardrobeArt.ORIGINAL_IDS.find(id)+1 if id in WardrobeArt.ORIGINAL_IDS else 0)
	head_picker.select(int(parts[1]) if parts.size() == 4 else 0)
	sleeve_picker.select(int(parts[2]) if parts.size() == 4 else 0)
	pants_picker.select(int(parts[3]) if parts.size() == 4 else 0)
	if is_instance_valid(preview): preview.appearance_id = id; preview.refresh_view(0)

func set_appearance(actor: int,id: String) -> void:
	if actor < 0 or actor > 1: return
	appearance_ids[actor] = WardrobeArt.valid_id(id)
	var config := ConfigFile.new()
	config.set_value("appearance","left",appearance_ids[0]); config.set_value("appearance","right",appearance_ids[1])
	if config.save(preferences_path) != OK: scope_label.text = "本机外观保存失败，请重试"
	appearance_changed.emit(actor,appearance_ids[actor]); sync_selection()

func load_preferences() -> void:
	var config := ConfigFile.new(); config.load(preferences_path)
	for index in 2:
		appearance_ids[index] = WardrobeArt.valid_id(config.get_value("appearance","left" if index == 0 else "right","current"))
		appearance_changed.emit(index,appearance_ids[index])
	sync_selection()
