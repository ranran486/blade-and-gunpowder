class_name TouchControls
extends Node2D

const BUTTONS: Array = [
	["gun", "枪", Vector2(590, 313)]
]
var screen_extra := Vector2.ZERO
var ui_font: Font = SystemFont.new()
var selected_stance: int = CombatState.Stance.MIDDLE
var gesture := BladeGesture.new()
var foot := FootworkGesture.new()
var posture_source: Callable
var ammo_source: Callable
var recoil_left: float = 0.0
var firearm_ammo: int = CombatTuning.AMMO:
	set(value):
		if value < firearm_ammo and UiSymbols.motion_enabled: recoil_left = .14
		firearm_ammo = value
var firearm_reloading: bool = false
var firearm_reload_left: float = 0.0
var firearm_icon: Texture2D
var knife_pending: bool = false
var reload_pending: bool = false

func request_reload() -> void:
	if not input_enabled or not is_visible_in_tree(): return
	reload_pending = true
	knife_pending = false; touch_release_pending = false
	keyboard_selection = false; cut_buffer.clear(); gesture.cancel()
	selected_aim = 0.0; selected_stance = CombatState.Stance.MIDDLE
	gesture.aim_angle = 0.0
var pending_stance: int = CombatState.Stance.MIDDLE
var selected_aim: float = 0.0
var pending_aim: float = 0.0
var pending_slash: float = 0.0
var cancel_pending: bool = false
var can_adjust: bool = true
var phase_source: Callable
var start_source: Callable
var release_source: Callable
var cut_state_source: Callable
var cut_buffer: Dictionary = {}
var state_source: Callable
var facing_source: Callable
var evasion_source: Callable
var motion_status_source: Callable
var show_input_status: bool = false
var pad_style := StyleBoxFlat.new()
var touch_release_pending: bool = false
var input_enabled: bool = true
var keyboard_selection: bool = false
var pad_dodge_latched: bool = false
var cancel_dodge_pending: bool = false
var buttons: Array = BUTTONS.duplicate(true)
var gun_button: TouchScreenButton
const LAYOUT_PATH := "user://sword_pad_layout.cfg"
const FOOT_LAYOUT_PATH := "user://footwork_layout.cfg"


func _ready() -> void:
	firearm_icon = FirearmIcon.texture()
	pad_style.bg_color = Color(0.035,0.05,0.055,0.88)
	pad_style.border_color = Color("b69a6c")
	pad_style.set_border_width_all(1)
	for info in buttons:
		var button := TouchScreenButton.new()
		var shape := CircleShape2D.new()
		shape.radius = 28
		button.shape = shape
		button.position = info[2]
		button.action = info[0]
		button.passby_press = info[0] != "gun"
		add_child(button)
		if info[0] == "gun": gun_button = button
	if load_foot_layout() != OK: configure_foot(1.0,CombatTuning.FOOT_CENTER)
	if load_layout() != OK:
		configure_layout(1.0, CombatTuning.BLADE_CENTER)

func load_layout(path: String = LAYOUT_PATH) -> Error:
	var config := ConfigFile.new()
	var error: Error = config.load(path)
	if error != OK: return error
	if int(config.get_value("pad","version",0)) not in [1,2]: return ERR_FILE_UNRECOGNIZED
	gesture.sensitivity = clampf(float(config.get_value("pad","sensitivity",1.0)),0.7,1.3)
	configure_layout(float(config.get_value("pad","scale",1.0)),Vector2(float(config.get_value("pad","x",CombatTuning.BLADE_CENTER.x)),float(config.get_value("pad","y",CombatTuning.BLADE_CENTER.y))),float(config.get_value("pad","spacing",CombatTuning.BLADE_TARGET_DISTANCE)))
	return OK

func configure_layout(size_scale: float, requested_center: Vector2, distance: float = CombatTuning.BLADE_TARGET_DISTANCE) -> void:
	reset_controls()
	gesture.layout_scale = clampf(size_scale,0.7,1.3)
	gesture.target_distance = clampf(distance,56*gesture.layout_scale+10,130)
	gesture.center = Vector2(clampf(requested_center.x,maxf(340,324+22*gesture.layout_scale),632-gesture.target_distance-CombatTuning.BLADE_TARGET_RADIUS*gesture.layout_scale),clampf(requested_center.y,96+65*gesture.layout_scale,352-58*gesture.layout_scale))
	gesture.center += screen_extra
	gesture.cursor = gesture.center
	var gun_position := Vector2(590,313)+screen_extra
	gesture.screen_size = Vector2(640,360)+screen_extra
	foot.screen_size = gesture.screen_size
	gesture.gun_position = gun_position
	buttons[0][2] = gun_position
	if gun_button != null: gun_button.position = gun_position
	queue_redraw()

func set_screen_size(size_value: Vector2) -> void:
	var new_extra: Vector2 = (size_value-Vector2(640,360)).max(Vector2.ZERO)
	if new_extra == screen_extra: return
	var blade_center: Vector2 = gesture.center-screen_extra
	var foot_center: Vector2 = foot.center-Vector2(0,screen_extra.y)
	screen_extra = new_extra
	configure_layout(gesture.layout_scale,blade_center,gesture.target_distance)
	configure_foot(foot.layout_scale,foot_center,foot.travel)

func save_layout(path: String = LAYOUT_PATH) -> Error:
	var config := ConfigFile.new()
	config.set_value("pad","version",2)
	config.set_value("pad","sensitivity",gesture.sensitivity)
	config.set_value("pad","scale",gesture.layout_scale)
	config.set_value("pad","x",gesture.center.x-screen_extra.x)
	config.set_value("pad","y",gesture.center.y-screen_extra.y)
	config.set_value("pad","spacing",gesture.target_distance)
	return config.save(path)

func configure_foot(size_scale: float, requested: Vector2, distance: float = CombatTuning.FOOT_TRAVEL) -> void:
	reset_controls()
	foot.layout_scale = clampf(size_scale,0.7,1.3)
	foot.sensitivity = foot.layout_scale
	foot.travel = clampf(distance,44,72)
	foot.center = Vector2(clampf(requested.x,8+72*foot.layout_scale,312-72*foot.layout_scale),clampf(requested.y,220,352-54*foot.layout_scale))
	foot.center.y += screen_extra.y
	foot.cursor = foot.center
	queue_redraw()

func save_foot_layout(path: String = FOOT_LAYOUT_PATH) -> Error:
	var config := ConfigFile.new()
	config.set_value("foot","version",2)
	config.set_value("foot","scale",foot.layout_scale)
	config.set_value("foot","x",CombatTuning.FOOT_CENTER.x)
	config.set_value("foot","y",CombatTuning.FOOT_CENTER.y)
	config.set_value("foot","travel",foot.travel)
	return config.save(path)

func load_foot_layout(path: String = FOOT_LAYOUT_PATH) -> Error:
	var config := ConfigFile.new()
	var error: Error = config.load(path)
	if error != OK: return error
	if int(config.get_value("foot","version",0)) not in [1,2]: return ERR_FILE_UNRECOGNIZED
	configure_foot(float(config.get_value("foot","scale",1.0)),Vector2(float(config.get_value("foot","x",CombatTuning.FOOT_CENTER.x)),float(config.get_value("foot","y",CombatTuning.FOOT_CENTER.y))),float(config.get_value("foot","travel",CombatTuning.FOOT_TRAVEL)))
	return OK

func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	reset_controls()
	for child in get_children():
		if child is TouchScreenButton: child.set_process_input(enabled)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not input_enabled: return
	var change_allowed: bool = bool(phase_source.call()) if phase_source.is_valid() else can_adjust
	var start_allowed: bool = bool(start_source.call()) if start_source.is_valid() else change_allowed
	var release_allowed: bool = bool(release_source.call()) if release_source.is_valid() else start_allowed
	var cut_state: Dictionary = cut_state_source.call() if cut_state_source.is_valid() else {}
	var buffer_allowed: bool = can_buffer_cut(cut_state)
	change_allowed = change_allowed or buffer_allowed
	start_allowed = start_allowed or buffer_allowed
	if change_allowed: gesture.resume_aim(selected_aim)
	if event is InputEventScreenTouch:
		var canceled: bool = event.canceled
		var point: Vector2 = get_global_transform_with_canvas().affine_inverse()*event.position
		var step_allowed: bool = bool(evasion_source.call()) if evasion_source.is_valid() else start_allowed and (str(state_source.call()) if state_source.is_valid() else "idle") == "idle" and (str(posture_source.call()) if posture_source.is_valid() else "stand") == "stand"
		if event.pressed and foot.begin(event.index,point,-1.0,step_allowed):
			get_viewport().set_input_as_handled()
			return
		elif not event.pressed and event.index == foot.finger:
			if canceled:
				foot.cancel()
				cancel_dodge_pending = true
			else: foot.finish(event.index,-1.0,point)
			get_viewport().set_input_as_handled()
			return
		if event.pressed and gesture.finger < 0 and gesture.contains_point(point):
			cut_buffer.clear() # A new contact supersedes a previous buffered release.
			gesture.begin(event.index,point,selected_aim,start_allowed and not knife_pending and not touch_release_pending)
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == gesture.finger:
			if canceled: cut_buffer.clear()
			var was_attack: bool = gesture.attack_pressed
			if canceled and was_attack:
				cancel_pending = true
				knife_pending = false
			var released: bool = gesture.finish(event.index,point,canceled,change_allowed)
			accept_gesture(change_allowed)
			if released and release_allowed:
				knife_pending = true
				pending_aim = selected_aim
				pending_stance = selected_stance
				pending_slash = gesture.slash_angle
				touch_release_pending = true
			elif released and buffer_allowed:
				cut_buffer = {"action":cut_state["action"],"slash":gesture.slash_angle,"aim":selected_aim,"stance":selected_stance}
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == foot.finger:
		foot.drag(get_global_transform_with_canvas().affine_inverse()*event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == gesture.finger:
		gesture.drag(get_global_transform_with_canvas().affine_inverse()*event.position,change_allowed,start_allowed and not knife_pending and not touch_release_pending)
		accept_gesture(change_allowed)
		get_viewport().set_input_as_handled()

func accept_gesture(can_change: bool) -> void:
	if can_change:
		selected_aim = gesture.aim_angle
		selected_stance = CombatTuning.cut_family(selected_aim)
	if gesture.attack_pressed or touch_release_pending or knife_pending:
		pending_slash = gesture.slash_angle
		if knife_pending:
			pending_aim = selected_aim
			pending_stance = selected_stance

func can_buffer_cut(state: Dictionary) -> bool:
	return bool(state.get("alive",false)) and state.get("phase","") == "knife_recovery" and bool(state.get("free",false)) and float(state.get("left",INF)) <= CombatTuning.TOUCH_CUT_BUFFER+0.000001

func command(can_change: bool = true) -> Dictionary:
	if not input_enabled: return {}
	var phase: String = str(state_source.call()) if state_source.is_valid() else "idle"
	var cut_state: Dictionary = cut_state_source.call() if cut_state_source.is_valid() else {}
	var buffer_allowed: bool = can_buffer_cut(cut_state)
	var select_allowed: bool = can_change or buffer_allowed
	if not can_change and phase != "block_recovery":
		keyboard_selection = false
	if gesture.attack_pressed and not select_allowed and phase != "block_recovery":
		# A held finger cannot revive a cut that was interrupted by contact.
		gesture.mode = "blocked"
		gesture.attack_pressed = false
		gesture.holding_attack = false
		knife_pending = false
		touch_release_pending = false
	can_adjust = can_change
	if select_allowed:
		gesture.resume_aim(selected_aim)
	if can_change:
		if Input.is_action_just_pressed("stance_high"): selected_aim = -PI/2
		if Input.is_action_just_pressed("stance_low"): selected_aim = PI/2
		if Input.is_action_just_pressed("stance_middle"): selected_aim = 0
		var stick := Vector2(Input.get_joy_axis(Input.get_connected_joypads()[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(Input.get_connected_joypads()[0], JOY_AXIS_RIGHT_Y)) if not Input.get_connected_joypads().is_empty() else Vector2.ZERO
		if stick.length() > 0.3:
			selected_aim = clampf(stick.angle(),CombatTuning.AIM_MIN,CombatTuning.AIM_MAX)
		selected_stance = CombatTuning.cut_family(selected_aim)
	var can_start: bool = bool(start_source.call()) if start_source.is_valid() else can_change
	var step_allowed: bool = bool(evasion_source.call()) if evasion_source.is_valid() else can_start and phase == "idle" and (not posture_source.is_valid() or str(posture_source.call()) == "stand")
	if not step_allowed: foot.block_taps()
	if Input.is_action_just_pressed("knife"):
		keyboard_selection = can_start and not knife_pending
	var keyboard_release: bool = Input.is_action_just_released("knife") and keyboard_selection
	if Input.is_action_just_released("knife"): keyboard_selection = false
	var can_release: bool = bool(release_source.call()) if release_source.is_valid() else can_start
	var buffered_release: bool = false
	if not cut_buffer.is_empty():
		if not bool(cut_state.get("alive",false)) or int(cut_state.get("action",-1)) != int(cut_buffer["action"]) or phase not in ["knife_recovery","idle"] or not bool(cut_state.get("free",false)) or cancel_pending or phase == "knife_recovery" and not buffer_allowed:
			cut_buffer.clear()
		elif can_release and phase == "idle":
			knife_pending = true; touch_release_pending = true; buffered_release = true
			pending_aim = float(cut_buffer["aim"]); pending_slash = float(cut_buffer["slash"]); pending_stance = int(cut_buffer["stance"])
			cut_buffer.clear()
	var attack: bool = can_release and (knife_pending or keyboard_release)
	var command_stance: int = pending_stance if knife_pending and can_change else selected_stance
	var command_aim: float = pending_aim if knife_pending and can_change else selected_aim
	var command_slash: float = pending_slash if knife_pending or gesture.attack_pressed or touch_release_pending else clampf(selected_aim,-PI/2,PI/2)
	var canceled: bool = cancel_pending
	knife_pending = false
	cancel_pending = false
	touch_release_pending = false
	var move_axis: float = foot.axis if foot.finger >= 0 else Input.get_axis("move_left","move_right")
	var dodge: bool = foot.consume_dodge() or Input.is_action_just_pressed("dodge")
	var crouch: bool = Input.is_action_pressed("crouch") if foot.finger < 0 else false
	var sidestep: bool = Input.is_action_pressed("sidestep") if foot.finger < 0 else false
	if foot.finger < 0 and not Input.get_connected_joypads().is_empty():
		var left_stick := Vector2(Input.get_joy_axis(Input.get_connected_joypads()[0],JOY_AXIS_LEFT_X),Input.get_joy_axis(Input.get_connected_joypads()[0],JOY_AXIS_LEFT_Y))
		var down: bool = left_stick.y > 0.55 and left_stick.y > absf(left_stick.x)+0.15
		if down and not pad_dodge_latched: dodge = true
		if left_stick.length() < 0.35: pad_dodge_latched = false
		elif down: pad_dodge_latched = true
	if crouch or sidestep: move_axis = 0.0
	else: move_axis = signf(move_axis) if absf(move_axis) > 0.2 else 0.0
	var cancel_dodge: bool = cancel_dodge_pending
	cancel_dodge_pending = false
	var step_axis: float = foot.consume_step()
	var facing: int = int(facing_source.call()) if facing_source.is_valid() else 1
	if step_axis*facing > 0: step_axis = 0.0
	var relative_step: bool = false
	if Input.is_action_just_pressed("step_forward"): step_axis = 1.0
	if Input.is_action_just_pressed("step_back"): step_axis = -1.0
	var gun_requested: bool = Input.is_action_just_pressed("gun")
	var reload_requested: bool = reload_pending or Input.is_action_just_pressed("reload")
	# Resolve at the input tick against the controlled actor, including LAN red.
	# A new empty trigger uses the existing reload command, never auto-reloads.
	if gun_requested and ammo_source.is_valid() and int(ammo_source.call()) <= 0:
		gun_requested = false
		reload_requested = true
	reload_pending = false
	if reload_requested:
		request_reload(); reload_pending = false
		attack = false; gun_requested = false; dodge = false; step_axis = 0.0
	if dodge or step_axis != 0 or cancel_dodge or gun_requested or reload_requested:
		cut_buffer.clear()
		if buffered_release: attack = false
	relative_step = Input.is_action_just_pressed("step_forward") or Input.is_action_just_pressed("step_back")
	return {"move":move_axis,"step":step_axis,"step_relative":relative_step,"crouch":crouch,"sidestep":sidestep,"dodge":dodge,"bullet_dodge":dodge,"defense_hold":foot.finger >= 0 and foot.crouch or Input.is_action_pressed("dodge") or pad_dodge_latched,"cancel_dodge":cancel_dodge, "stance": command_stance,"aim":command_aim,"slash":command_slash,"knife_hold":gesture.holding_attack and gesture.finger >= 0 or keyboard_selection,"cancel_knife":canceled, "knife": attack, "gun": gun_requested,"reload":reload_requested}

func reset_controls(preserve_aim: bool = true) -> void:
	# Hiding releases TouchScreenButton's internal finger, not just Input's action.
	# Otherwise a resized canvas or background transition can retain an old contact.
	if gun_button != null and gun_button.is_pressed():
		var was_visible: bool = gun_button.visible
		gun_button.hide()
		gun_button.visible = was_visible
	if not preserve_aim:
		selected_stance = CombatState.Stance.MIDDLE
		selected_aim = 0.0
	gesture.aim_angle = selected_aim
	gesture.cancel()
	foot.cancel()
	pad_dodge_latched = false
	cancel_dodge_pending = false
	keyboard_selection = false
	knife_pending = false
	reload_pending = false
	cancel_pending = false
	touch_release_pending = false
	cut_buffer.clear()
	pending_stance = CombatState.Stance.MIDDLE
	release_actions()

func _process(_delta: float) -> void:
	recoil_left = maxf(0,recoil_left-_delta) if UiSymbols.motion_enabled else 0
	queue_redraw()

func _draw() -> void:
	var posture: String = str(posture_source.call()) if posture_source.is_valid() else "stand"
	var paper := Color("d8ccB6")
	# Visual feedback uses the existing contact positions; input geometry is unchanged.
	if not show_input_status:
		if foot.finger >= 0:
			draw_arc(foot.landing,15,0,TAU,24,Color(.72,.65,.51,.35),1)
			draw_line(foot.landing,foot.cursor,Color(.83,.74,.55,.6),1)
			draw_circle(foot.cursor,3,paper)
	var feedback: String = selection_feedback()
	if not feedback.is_empty():
		var point := Vector2(clampf(gesture.cursor.x,(640+screen_extra.x)/2+48,592+screen_extra.x),clampf(gesture.cursor.y-36,70,310+screen_extra.y))
		if gesture.mode in ["blocked","aim"] and cut_buffer.is_empty():
			UiSymbols.draw_icon(self,"clock" if gesture.mode == "blocked" else "controls",Rect2(point-Vector2(12,16),Vector2(24,24)))
		else:
			var angle: float = float(cut_buffer["slash"]) if not cut_buffer.is_empty() else gesture.slash_angle
			var family: int = CombatTuning.cut_family(angle)
			draw_set_transform(point,[-PI/3,0.0,PI/3][family])
			UiSymbols.draw_icon(self,"sword",Rect2(-12,-16,24,24)); draw_set_transform(Vector2.ZERO)
	if show_input_status:
		var direction: String = "左" if foot.axis < 0 else ("右" if foot.axis > 0 else "中立")
		var status: String = str(motion_status_source.call()) if motion_status_source.is_valid() else ""
		var contact: String = "左手已识别 · "+direction if foot.finger >= 0 else "左手未按下"
		draw_string(ui_font,Vector2(12,326+screen_extra.y),contact+" · "+status,HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("fff1ad"))
		if foot.finger >= 0:
			draw_arc(foot.center,7,0,TAU,24,Color("fff1ad"),1)
			draw_line(foot.center,foot.cursor,Color("fff1ad"),1)
		var right_status: String = "右手未按下" if gesture.finger < 0 else ("动作恢复中 · 保持触点" if gesture.mode == "blocked" else ("已恢复 · 滑动选刀" if gesture.mode == "aim" else "选刀中 · 松手斩"))
		draw_string(ui_font,Vector2((640+screen_extra.x)/2+12,326+screen_extra.y),right_status,HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("fff1ad"))
	for info in buttons:
		var pressed: bool = Input.is_action_pressed(info[0])
		var point: Vector2 = info[2]
		if firearm_icon != null:
			var dimensions := Vector2(44,24) if not pressed else Vector2(42,23)
			var kick: float = sin((1-recoil_left/.14)*PI)*3 if recoil_left > 0 else 0.0
			var box := Rect2((point-Vector2(dimensions.x/2+kick,dimensions.y/2+5+kick*.5)).round(),dimensions)
			draw_texture_rect(firearm_icon,Rect2(box.position+Vector2(1,1),box.size),false,Color(0,0,0,.6))
			draw_texture_rect(firearm_icon,box,false,Color("ffe4a8") if pressed else Color.WHITE)
		else:
			# Existing no-resource fallback remains usable, also without a button frame.
			draw_rect(Rect2(point+Vector2(-17,-12),Vector2(34,5)),paper)
			draw_rect(Rect2(point+Vector2(-17,-7),Vector2(14,5)),paper)
			draw_line(point+Vector2(-12,-3),point+Vector2(-16,5),Color("a48d69"),5)
		if firearm_reloading:
			var progress: float = clampf(1.0-firearm_reload_left/CombatTuning.RELOAD_DURATION,0,1)
			draw_line(point+Vector2(-18,24),point+Vector2(18,24),Color(0.07,.09,.08,.8),2)
			if progress > 0: draw_line(point+Vector2(-18,24),point+Vector2(-18+36*progress,24),Color("e4c38a"),2)
		if firearm_reloading or firearm_ammo == 0:
			UiSymbols.draw_icon(self,"reload",Rect2(point+Vector2(20,-10),Vector2(16,16)))
	if show_input_status:
		draw_string(ui_font,Vector2(12,350+screen_extra.y),"滑动走 · 后方双击后撤 · 下滑斩/按住防",HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("d4a76a"))
		var hint: String = "右半屏滑动选刀 · 松手斩" if posture == "stand" else "松手斩 · 先起身"
		draw_string(ui_font,Vector2((640+screen_extra.x)/2+12,350+screen_extra.y),hint,HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("d4a76a"))

func firearm_caption() -> String:
	return "换弹中" if firearm_reloading else ("换弹" if firearm_ammo == 0 else "射击")

func selection_feedback() -> String:
	if not cut_buffer.is_empty(): return "待斩 · "+["上","中","下"][CombatTuning.cut_family(float(cut_buffer["slash"]))]
	if gesture.finger < 0: return ""
	if gesture.mode == "blocked" or gesture.mode == "aim": return "稍候" if gesture.mode == "blocked" else "滑动选刀"
	return ["上斩","中斩","下斩"][CombatTuning.cut_family(gesture.slash_angle)]

static func install_actions() -> void:
	if InputMap.has_action("guard"): InputMap.erase_action("guard")
	var bindings: Dictionary = {"move_left": KEY_A, "move_right": KEY_D, "knife": KEY_J, "gun": KEY_L,"reload":KEY_R, "stance_high": KEY_W, "stance_low": KEY_S, "stance_middle": KEY_E,"dodge":KEY_SPACE,"crouch":KEY_Q,"sidestep":KEY_C,"step_forward":KEY_F,"step_back":KEY_V}
	var pads: Dictionary = {"move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT, "knife": JOY_BUTTON_A, "gun": JOY_BUTTON_B,"dodge":JOY_BUTTON_X,"reload":JOY_BUTTON_Y}
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
			var key := InputEventKey.new()
			key.physical_keycode = bindings[action]
			InputMap.action_add_event(action, key)
			if pads.has(action):
				var pad := InputEventJoypadButton.new()
				pad.button_index = pads[action]
				InputMap.action_add_event(action, pad)
	for direction in [-1.0, 1.0]:
		var stick := InputEventJoypadMotion.new()
		stick.axis = JOY_AXIS_LEFT_X
		stick.axis_value = direction
		InputMap.action_add_event("move_left" if direction < 0 else "move_right", stick)

static func release_actions() -> void:
	for action in ["move_left", "move_right", "knife", "gun", "reload", "stance_high", "stance_low", "stance_middle","crouch","sidestep","dodge","step_forward","step_back"]:
		Input.action_release(action)
