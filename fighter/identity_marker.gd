class_name IdentityMarker
extends Node2D

var label := Label.new()
var identity: String = ""

func _ready() -> void:
	position = Vector2(0,-87)
	z_index = 5
	label.position = Vector2(-18,-10); label.size = Vector2(36,14)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",10)
	label.add_theme_color_override("font_color",Color("eee9db"))
	label.add_theme_color_override("font_outline_color",Color("141a20"))
	label.add_theme_constant_override("outline_size",3)
	add_child(label); label.hide()

func set_identity(value: String,alive: bool) -> void:
	if identity != value:
		identity = value
		label.text = value
	visible = alive; queue_redraw()

func _draw() -> void:
	if identity.contains("你"):
		draw_colored_polygon(PackedVector2Array([Vector2(-4,-7),Vector2(4,-7),Vector2(0,-2)]),GameUiTheme.PAPER)
	else:
		draw_polyline(PackedVector2Array([Vector2(0,-9),Vector2(3,-5),Vector2(0,-1),Vector2(-3,-5),Vector2(0,-9)]),GameUiTheme.BRASS,1,true)
