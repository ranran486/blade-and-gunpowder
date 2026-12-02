class_name SymbolButton
extends Button

signal hint_requested(value: String)
var symbol_name: String = ""
var symbol_size: float = 32.0
var selected: bool = false
var hover_amount: float = 0.0
var reveal: float = 1.0:
	set(value): reveal = value; queue_redraw()
var entrance: Tween
var holding: bool = false
var hold_age: float = 0.0
var hold_disabled: bool = false
var permission_disabled: bool = false
var description := Label.new()
var description_left: float = 0.0

func _ready() -> void:
	description.mouse_filter = Control.MOUSE_FILTER_IGNORE
	description.add_theme_font_size_override("font_size",12)
	description.add_theme_color_override("font_color",GameUiTheme.PAPER)
	description.add_theme_color_override("font_shadow_color",GameUiTheme.INK)
	description.add_theme_constant_override("shadow_offset_y",1)
	add_child(description); description.hide()
	tooltip_text = text if tooltip_text.is_empty() else tooltip_text
	for state in ["normal","hover","pressed","focus","disabled"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	for state in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color","font_disabled_color","font_shadow_color","font_outline_color"]:
		add_theme_color_override(state,Color.TRANSPARENT)
	add_theme_font_size_override("font_size",1)
	mouse_entered.connect(wake); mouse_exited.connect(wake)
	focus_entered.connect(wake); focus_exited.connect(wake)
	button_down.connect(func() -> void: holding = true; hold_age = 0; wake())
	button_up.connect(func() -> void: holding = false; wake())
	set_process_input(false); set_process(false)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree(): release_hold())

func wake() -> void:
	set_process(true); queue_redraw()

func animate_entrance(delay: float = 0.0) -> void:
	if entrance != null and entrance.is_valid(): entrance.kill()
	if not UiSymbols.motion_enabled: reveal = 1; return
	reveal = 0
	entrance = create_tween()
	if delay > 0: entrance.tween_interval(delay)
	entrance.tween_property(self,"reveal",1.0,.19).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _process(delta: float) -> void:
	if description_left > 0:
		description_left = maxf(0,description_left-delta); description.visible = description_left > 0
	var target: float = 1.0 if not disabled and (is_hovered() or has_focus()) else 0.0
	hover_amount = move_toward(hover_amount,target,delta*7) if UiSymbols.motion_enabled else target
	if holding and not disabled:
		hold_age += delta
		if hold_age >= .55:
			holding = false; hold_disabled = true; disabled = true
			call_deferred("restore_native_input")
			set_process_input(true)
			if hint_requested.get_connections().is_empty(): show_description()
			else: hint_requested.emit(tooltip_text)
	queue_redraw()
	if not holding and description_left <= 0 and is_equal_approx(hover_amount,target): set_process(false)

func release_hold() -> void:
	holding = false
	if hold_disabled:
		hold_disabled = false; disabled = permission_disabled
	set_process_input(false)
	if not is_visible_in_tree(): description.hide(); description_left = 0

func set_authorized(enabled: bool) -> void:
	permission_disabled = not enabled; disabled = permission_disabled

func restore_native_input() -> void:
	# Cancel BaseButton activation, then let the native GUI receive the release.
	# Keeping it disabled until touch-up strands Godot's touch-to-mouse capture.
	disabled = permission_disabled

func show_description() -> void:
	description.text = tooltip_text; description.reset_size()
	description.position = Vector2((size.x-description.size.x)/2,size.y+4)
	description.show(); description_left = 2.0; set_process(true)

func _input(event: InputEvent) -> void:
	if hold_disabled and (event is InputEventScreenTouch and not event.pressed or event is InputEventMouseButton and not event.pressed or event is InputEventJoypadButton and not event.pressed or event is InputEventKey and not event.pressed):
		call_deferred("release_hold")

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: release_hold()

func _draw() -> void:
	var id: String = symbol_name if not symbol_name.is_empty() else UiSymbols.for_caption(text)
	var amount: float = hover_amount if not disabled else 0.0
	var center: Vector2 = size/2+Vector2(0,((1-reveal)*6-amount*2) if UiSymbols.motion_enabled else 0)
	var scale_value: float = .94 if is_pressed() and UiSymbols.motion_enabled else 1.0
	var width: float = symbol_size*scale_value
	if selected or amount > 0:
		draw_circle(center,23,Color(.8,.65,.38,.055*maxf(amount,.6 if selected else 0)))
		var line_width: float = 22*maxf(amount,1.0 if selected else 0)
		draw_line(Vector2(size.x/2-line_width/2,size.y-5),Vector2(size.x/2+line_width/2,size.y-5),Color(.84,.7,.43,reveal),1)
	if id == "gear" and UiSymbols.motion_enabled: draw_set_transform(center,deg_to_rad(28)*amount); center = Vector2.ZERO
	UiSymbols.draw_icon(self,id,Rect2(center-Vector2.ONE*width/2,Vector2.ONE*width),Color(1+amount*.1,1+amount*.1,1+amount*.1,(.35 if disabled else 1.0)*reveal))
