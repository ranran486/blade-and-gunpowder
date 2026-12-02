class_name FootworkGesture
extends RefCounted

# Touch ownership and deadzone remapping adapted from Virtual-Joystick-Godot.
# Copyright (c) 2019 Marco Fazio; MIT, third_party/virtual-joystick/LICENSE.
# Source b90891ee990881757105883677adbb619f4c319c. Crouch hysteresis is ours.
var finger: int = -1
var center: Vector2 = CombatTuning.FOOT_CENTER
var layout_scale: float = 1.0
var travel: float = CombatTuning.FOOT_TRAVEL
var cursor: Vector2 = center
var axis: float = 0.0
var crouch: bool = false
var sidestep: bool = false
var intent: String = ""
var vertical_origin: float = 0.0
var dodge_pending: bool = false
var stroke_origin: Vector2 = Vector2.ZERO
var screen_size := Vector2(640,360)
var landing := Vector2.ZERO
var pressed_at: float = 0.0
var tap_eligible: bool = false
var paired_tap: bool = false
var last_tap_time: float = -10.0
var last_tap_axis: float = 0.0
var last_tap_point := Vector2.ZERO
var step_pending: float = 0.0
var sensitivity: float = 1.0

func clock_time(now: float) -> float:
	return Time.get_ticks_msec()/1000.0 if now < 0 else now

func contains(point: Vector2) -> bool:
	return point.x >= 0 and point.x < screen_size.x/2 and point.y >= 54 and point.y <= screen_size.y

func tap_axis(point: Vector2) -> float:
	return -1.0 if point.x < screen_size.x/4 else 1.0

func clear_taps() -> void:
	last_tap_time = -10.0; last_tap_axis = 0.0

func block_taps() -> void:
	clear_taps(); tap_eligible = false; step_pending = 0.0

func begin(index: int, point: Vector2, now: float = -1.0, step_allowed: bool = true) -> bool:
	if finger >= 0 or not contains(point): return false
	finger = index
	center = point
	landing = point
	pressed_at = clock_time(now)
	tap_eligible = step_allowed
	paired_tap = false
	var direction: float = tap_axis(point)
	if step_allowed and direction == last_tap_axis and pressed_at-last_tap_time <= CombatTuning.STEP_TAP_INTERVAL and point.distance_to(last_tap_point) <= CombatTuning.STEP_TAP_RADIUS:
		step_pending = direction
		paired_tap = true
	clear_taps()
	vertical_origin = point.y
	stroke_origin = point
	drag(point,now)
	return true

func drag(point: Vector2, _now: float = -1.0) -> void:
	if finger < 0: return
	var vector: Vector2 = (point-center)*sensitivity
	vector.y = (point.y-vertical_origin)*sensitivity
	var stroke: Vector2 = (point-stroke_origin)*sensitivity
	if point.distance_to(landing) > CombatTuning.STEP_TAP_SLOP:
		tap_eligible = false
		clear_taps()
	if stroke_origin.y < vertical_origin and point.y <= vertical_origin:
		# Returning from an upward excursion is not a new downward dodge.
		stroke_origin = point
		stroke = Vector2.ZERO
	if not crouch and absf(stroke.x) > CombatTuning.FOOT_DEADZONE and stroke.x*(cursor.x-center.x) < 0:
		# A walk curving back across its landing is still a return stroke.
		# Use the previous sample, including when the new one crosses center.
		# Small inward drift must still allow a deliberate downward swipe.
		stroke_origin = point
		stroke = Vector2.ZERO
	if crouch:
		if stroke.y < CombatTuning.FOOT_CROUCH_EXIT or absf(stroke.x) > travel*0.5 and stroke.y < absf(stroke.x)*CombatTuning.FOOT_DODGE_SLOPE:
			crouch = false
			stroke_origin = point
	elif stroke.y >= CombatTuning.FOOT_CROUCH_ENTER and stroke.y >= absf(stroke.x)*CombatTuning.FOOT_DODGE_SLOPE:
		crouch = true
		dodge_pending = true
		step_pending = 0.0
		tap_eligible = false
		clear_taps()
	elif stroke.y < 0 or absf(stroke.x) >= 14.0 and absf(stroke.x)*CombatTuning.FOOT_DODGE_SLOPE > stroke.y:
		# A horizontal stroke establishes a fresh anchor for a deliberate down
		# stroke, including while already walking. Curved horizontal drift does
		# not accumulate vertical distance from the original finger landing.
		stroke_origin = point
	# Down is the single dodge gesture. Crouch here is only its hysteresis
	# latch; the host chooses the actual posture and finite duration.
	sidestep = false
	intent = "dodge" if crouch else ("walk" if absf(vector.x) > CombatTuning.FOOT_DEADZONE else "")
	var deadzone: float = CombatTuning.FOOT_DEADZONE
	# The host stops motion during the posture; retain the horizontal command
	# so standing naturally resumes the direction without lifting the thumb.
	axis = 0.0 if absf(vector.x) <= deadzone else signf(vector.x)
	# Walking starts before tap slop is exhausted. Once any walk was issued,
	# this contact cannot arm a step that overrides the replanted thumb.
	if axis != 0.0:
		tap_eligible = false
		clear_taps()
	cursor = center+Vector2(clampf(vector.x,-travel,travel),clampf(vector.y,-CombatTuning.FOOT_DOWN_TRAVEL,CombatTuning.FOOT_DOWN_TRAVEL))*layout_scale

func finish(index: int, now: float = -1.0, point: Vector2 = Vector2.INF) -> void:
	if index != finger: return
	if point.is_finite(): drag(point,now)
	var stamp: float = clock_time(now)
	if tap_eligible and not paired_tap and stamp-pressed_at <= CombatTuning.STEP_TAP_HOLD:
		last_tap_time = stamp; last_tap_point = landing; last_tap_axis = tap_axis(landing)
	cancel(true)

func consume_step() -> float:
	var result: float = step_pending
	step_pending = 0.0
	return result

func consume_dodge() -> bool:
	var result: bool = dodge_pending
	dodge_pending = false
	return result

func cancel(preserve_pending: bool = false) -> void:
	if not preserve_pending: dodge_pending = false
	if not preserve_pending:
		step_pending = 0.0
		tap_eligible = false
		clear_taps()
	tap_eligible = false; paired_tap = false
	finger = -1
	axis = 0.0
	crouch = false
	sidestep = false
	intent = ""
	vertical_origin = center.y
	stroke_origin = center
	cursor = center
