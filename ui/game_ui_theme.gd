class_name GameUiTheme
extends RefCounted

const INK := Color("101719")
const PAPER := Color("e9dfce")
const BRASS := Color("b69a6c")
const MUTED := Color("a89e8c")
static var shared: Theme

static func install_menu_actions() -> void:
	# Keep combat A/knife untouched; visible GUI focus receives its confirm action.
	var confirm := InputEventJoypadButton.new(); confirm.button_index = JOY_BUTTON_A
	if not InputMap.action_has_event("ui_accept",confirm): InputMap.action_add_event("ui_accept",confirm)

static func surface(background: Color = INK,border: Color = Color("655a47")) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background; style.border_color = border
	style.set_border_width_all(0)
	style.content_margin_left = 10; style.content_margin_right = 10
	return style

static func create() -> Theme:
	if shared != null: return shared
	var theme := Theme.new()
	theme.default_font = SystemFont.new(); theme.default_font_size = 13
	for type in ["Label","Button","OptionButton","CheckButton","CheckBox","LineEdit","PopupMenu"]:
		theme.set_color("font_color",type,PAPER)
		theme.set_color("font_hover_color",type,Color("fff1d6"))
		theme.set_color("font_focus_color",type,Color("fff1d6"))
		theme.set_color("font_pressed_color",type,Color("fff1d6"))
		theme.set_color("font_disabled_color",type,Color("706f68"))
	for type in ["Button","OptionButton"]:
		for state in ["normal","hover","pressed","disabled","focus"]: theme.set_stylebox(state,type,StyleBoxEmpty.new())
	theme.set_stylebox("panel","Panel",surface())
	theme.set_stylebox("panel","PopupMenu",surface())
	theme.set_stylebox("hover","PopupMenu",surface(Color("514431"),BRASS))
	theme.set_stylebox("normal","LineEdit",surface(Color("0c1214")))
	theme.set_stylebox("focus","LineEdit",surface(Color.TRANSPARENT,BRASS))
	theme.set_stylebox("slider","HSlider",surface(Color("202727")))
	theme.set_stylebox("grabber_area","HSlider",surface(Color("b69a6c")))
	for type in ["CheckButton","CheckBox"]:
		for state in ["checked","unchecked","checked_disabled","unchecked_disabled"]:
			var image := Image.create(26,18,false,Image.FORMAT_RGBA8)
			image.fill(Color.TRANSPARENT)
			image.fill_rect(Rect2i(1,2,22,14),Color("655a47"))
			image.fill_rect(Rect2i(2,3,20,12),INK)
			if state.begins_with("checked"): image.fill_rect(Rect2i(5,6,14,6),BRASS)
			theme.set_icon(state,type,ImageTexture.create_from_image(image))
	shared = theme
	return theme
