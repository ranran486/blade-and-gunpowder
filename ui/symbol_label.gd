class_name SymbolLabel
extends Label

var symbol_name: String = ""

func _ready() -> void:
	add_theme_color_override("font_color",Color.TRANSPARENT)
	add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	add_theme_color_override("font_outline_color",Color.TRANSPARENT)
	mouse_filter = Control.MOUSE_FILTER_PASS

func _draw() -> void:
	tooltip_text = text
	if text.is_empty(): return
	if text.contains("失败"):
		draw_string(get_theme_font("font"),Vector2(0,14),text.split("\n")[0],HORIZONTAL_ALIGNMENT_LEFT,size.x,12,Color("f0b5a0"))
		return
	var id: String = symbol_name if not symbol_name.is_empty() else UiSymbols.for_caption(text)
	var point := Vector2(size.x/2-12,0) if horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER else Vector2.ZERO
	UiSymbols.draw_icon(self,id,Rect2(point,Vector2(24,24)))
	if text.contains("%"):
		draw_string(get_theme_font("font"),point+Vector2(34,16),text.get_slice("  ",1),HORIZONTAL_ALIGNMENT_LEFT,-1,13,GameUiTheme.PAPER)

func _gui_input(event: InputEvent) -> void:
	if text.is_empty(): return
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		var dialog := AcceptDialog.new(); dialog.title = "说明"; dialog.dialog_text = text
		add_child(dialog); dialog.popup_centered(Vector2i(480,150))
		dialog.confirmed.connect(dialog.queue_free); dialog.canceled.connect(dialog.queue_free)
		accept_event()
