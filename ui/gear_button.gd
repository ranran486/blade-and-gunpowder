extends Button

func _ready() -> void:
	text = ""; tooltip_text = "菜单"; focus_mode = Control.FOCUS_ALL
	for state in ["normal","hover","pressed","focus","disabled"]: add_theme_stylebox_override(state,StyleBoxEmpty.new())

func _draw() -> void:
	var center := size/2
	var points := PackedVector2Array()
	for index in 32:
		var radius: float = 9.0 if index%4 in [1,2] else 6.7
		points.append(center+Vector2.from_angle(index*TAU/32)*radius)
	var edge := points.duplicate(); edge.append(points[0])
	draw_polyline(edge,Color(0.02,.03,.03,.9),2)
	draw_colored_polygon(points,GameUiTheme.BRASS if is_pressed() or is_hovered() else Color("ddd7c6"))
	draw_circle(center,3,Color("242b29"))
	if has_focus():
		for index in 4: draw_arc(center,13,index*PI/2+.15,index*PI/2+.55,5,Color("e8c888"),1)
