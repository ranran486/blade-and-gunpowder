class_name BladeGesture
extends RefCounted

# Relative one-axis input. A captured finger retains its role until release.
var finger: int = -1
var mode: String = ""
var center: Vector2 = CombatTuning.BLADE_CENTER
var layout_scale: float = 1.0
var target_distance: float = CombatTuning.BLADE_TARGET_DISTANCE
var cursor: Vector2 = center
var start_point: Vector2 = center
var start_aim: float = 0.0
var aim_angle: float = 0.0
var slash_angle: float = 0.0
var holding_attack: bool = false
var attack_pressed: bool = false
var screen_size := Vector2(640,360)
var gun_position := Vector2(590,313)
var sensitivity: float = 1.0
var drag_started: bool = false

func aim_rect() -> Rect2:
	return Rect2(center-Vector2(22,58)*layout_scale,Vector2(44,116)*layout_scale)

func attack_position() -> Vector2:
	return center+Vector2(target_distance,16*layout_scale)

func contains_attack(point: Vector2) -> bool:
	return point.distance_to(attack_position()) <= CombatTuning.BLADE_TARGET_RADIUS*layout_scale

func contains_point(point: Vector2) -> bool:
	# Keep the HUD and firearm separate; ownership persists across these edges.
	return Rect2(Vector2(screen_size.x/2,48),Vector2(screen_size.x/2,screen_size.y-48)).has_point(point) and point.distance_to(gun_position) > 34

func begin(index: int, point: Vector2, current_aim: float, can_start: bool = true) -> bool:
	if finger >= 0 or not contains_point(point): return false
	finger = index
	start_point = point
	cursor = point
	start_aim = clampf(current_aim,CombatTuning.AIM_MIN,CombatTuning.AIM_MAX)
	aim_angle = start_aim
	slash_angle = start_aim
	drag_started = false
	mode = "attack" if can_start else "blocked"
	attack_pressed = mode == "attack"
	holding_attack = attack_pressed
	return attack_pressed

func resume_aim(current_aim: float) -> void:
	if finger < 0 or mode != "blocked": return
	# Recovery restores this finger's aim, but does not manufacture a cut.
	# Only a fresh drag sample may arm it; a release alone stays harmless.
	mode = "aim"
	aim_angle = clampf(current_aim,CombatTuning.AIM_MIN,CombatTuning.AIM_MAX)
	start_aim = aim_angle
	start_point = cursor
	drag_started = false

func drag(point: Vector2, can_change: bool = true, can_arm: bool = true) -> void:
	if finger < 0: return
	cursor = point
	if mode == "blocked": return
	if not can_change:
		start_point = point
		start_aim = aim_angle
		drag_started = false
		return
	var travel: float = point.y-start_point.y
	var screen_scale: float = screen_size.y/360.0
	if not drag_started or mode == "aim":
		var deadzone: float = CombatTuning.BLADE_DEADZONE*screen_scale
		if absf(travel) <= deadzone: return
		travel = signf(travel)*(absf(travel)-deadzone)
		drag_started = true
	aim_angle = clampf(start_aim+travel/(CombatTuning.BLADE_DRAG_DISTANCE*screen_scale)*sensitivity*(PI/2),CombatTuning.AIM_MIN,CombatTuning.AIM_MAX)
	# Rebase at every sample, including limits: reverse without paying back overshoot.
	start_point = point
	start_aim = aim_angle
	if mode == "aim" and can_arm:
		mode = "attack"
		attack_pressed = true
		holding_attack = true
	if attack_pressed: slash_angle = aim_angle

func finish(index: int, point: Vector2, canceled: bool = false, can_change: bool = true) -> bool:
	if index != finger or finger < 0: return false
	# A tiny lift sample must not flip the family chosen by the last drag.
	# Large final motion and taps without a drag still retain their last sample.
	var lift_drift: float = CombatTuning.BLADE_LIFT_DRIFT*screen_size.y/360.0
	if not canceled and (not drag_started or absf(point.y-cursor.y) > lift_drift): drag(point,can_change,false)
	var was_attack: bool = attack_pressed and not canceled
	finger = -1
	mode = ""
	holding_attack = false
	attack_pressed = false
	return was_attack

func cancel() -> void:
	finger = -1
	mode = ""
	holding_attack = false
	attack_pressed = false
