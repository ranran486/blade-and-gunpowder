class_name SymbolChoice
extends OptionButton

var symbol_name: String = "difficulty"

func _ready() -> void:
	for state in ["normal","hover","pressed","focus","disabled"]: add_theme_stylebox_override(state,StyleBoxEmpty.new())
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_disabled_color","font_shadow_color"]: add_theme_color_override(state,Color.TRANSPARENT)
	add_theme_font_size_override("font_size",1)

func _draw() -> void:
	if selected >= 0: tooltip_text = get_item_text(selected)
	UiSymbols.draw_icon(self,symbol_name,Rect2(8,(size.y-26)/2,26,26),Color(1,1,1,.4 if disabled else 1))
	var caption: String = "%d / %d"%[selected+1,item_count]
	draw_string(get_theme_font("font"),Vector2(size.x-84,size.y/2+5),caption,HORIZONTAL_ALIGNMENT_LEFT,65,13,GameUiTheme.PAPER)
	if has_focus(): draw_line(Vector2(8,size.y-2),Vector2(size.x-12,size.y-2),GameUiTheme.BRASS,1)
