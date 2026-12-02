class_name SymbolToggle
extends CheckButton

var symbol_name: String = "controls"

func _ready() -> void:
	tooltip_text = text
	for state in ["normal","hover","pressed","focus","disabled"]: add_theme_stylebox_override(state,StyleBoxEmpty.new())
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_disabled_color"]: add_theme_color_override(state,Color.TRANSPARENT)
	add_theme_font_size_override("font_size",1)
	var image := Image.create(1,1,false,Image.FORMAT_RGBA8); image.fill(Color.TRANSPARENT)
	for state in ["checked","unchecked","checked_disabled","unchecked_disabled"]: add_theme_icon_override(state,ImageTexture.create_from_image(image))

func _draw() -> void:
	UiSymbols.draw_icon(self,symbol_name,Rect2(8,(size.y-26)/2,26,26))
	UiSymbols.draw_icon(self,"check" if button_pressed else "close",Rect2(size.x-34,(size.y-24)/2,24,24),Color(1,1,1,1 if button_pressed else .45))
	if has_focus(): draw_line(Vector2(8,size.y-2),Vector2(size.x-10,size.y-2),GameUiTheme.BRASS,1)
