extends GutTest

func test_deadzone_then_small_and_full_push_have_the_same_speed() -> void:
	var pad := FootworkGesture.new()
	assert_true(pad.begin(1,pad.center))
	pad.drag(pad.center+Vector2(5,2))
	assert_eq(pad.axis,0.0)
	pad.drag(pad.center+Vector2(16,2))
	assert_eq(pad.axis,1.0)
	pad.drag(pad.center+Vector2(-31,0))
	assert_eq(pad.axis,-1.0)
	pad.drag(pad.center+Vector2(300,0))
	assert_eq(pad.axis,1.0)
	assert_false(pad.crouch)
	assert_eq(pad.cursor.x,pad.center.x+pad.travel)

func test_diagonal_horizontal_motion_does_not_accidentally_duck() -> void:
	var pad := FootworkGesture.new()
	pad.begin(1,pad.center)
	pad.drag(pad.center+Vector2(56,30))
	assert_eq(pad.axis,1.0)
	assert_false(pad.crouch)
	pad.drag(pad.center)
	pad.drag(pad.center+Vector2(12,36))
	assert_true(pad.crouch)
	assert_eq(pad.axis,1.0,"horizontal intention survives the finite dodge")

func test_crouch_hysteresis_avoids_jitter_then_center_rises() -> void:
	var pad := FootworkGesture.new()
	pad.begin(1,pad.center)
	pad.drag(pad.center+Vector2(0,28))
	assert_true(pad.crouch)
	pad.drag(pad.center+Vector2(3,23))
	assert_true(pad.crouch)
	pad.drag(pad.center+Vector2(0,CombatTuning.FOOT_CROUCH_EXIT-1))
	assert_false(pad.crouch)
	pad.drag(pad.center+Vector2(0,36))
	pad.drag(pad.center+Vector2(56,20))
	assert_false(pad.crouch)
	assert_eq(pad.axis,1.0)

func test_owner_is_retained_outside_pad_and_second_finger_cannot_steal() -> void:
	var pad := FootworkGesture.new()
	assert_false(pad.begin(1,Vector2(340,100)))
	assert_true(pad.begin(1,pad.center))
	assert_false(pad.begin(2,pad.center))
	pad.drag(Vector2(-100,500))
	assert_eq(pad.finger,1)
	pad.finish(2)
	assert_eq(pad.finger,1)
	pad.finish(1)
	assert_eq(pad.finger,-1)
	assert_eq(pad.axis,0.0)
	assert_false(pad.crouch)
	assert_eq(pad.cursor,pad.center)

func test_layout_scale_preserves_the_same_normalized_speed_and_duck() -> void:
	var pad := FootworkGesture.new()
	pad.layout_scale = 1.3
	pad.travel = 72
	pad.begin(1,pad.center)
	pad.drag(pad.center+Vector2(39*1.3,0))
	assert_eq(pad.axis,1.0)
	pad.drag(pad.center)
	pad.drag(pad.center+Vector2(0,36*1.3))
	assert_true(pad.crouch)
	pad.cancel()
	assert_eq(pad.axis,0.0)
	assert_false(pad.crouch)

func test_enter_hold_exit_are_stationary_and_not_instant() -> void:
	var state := CombatState.new()
	state.advance(1.0/60,{"crouch":true})
	assert_eq(state.posture,"crouch_enter")
	assert_eq(state.movement_factor(),0.0)
	state.advance(0.11,{"crouch":true})
	assert_eq(state.posture,"crouch_hold")
	state.advance(1.0/60,{})
	assert_eq(state.posture,"crouch_exit")
	assert_true(state.can_guard(),"passive duck return still allows guard")
	state.advance(0.13,{})
	assert_eq(state.posture,"stand")
	assert_eq(state.movement_factor(),1.0)

func test_dodge_release_rises_before_exactly_one_locked_cut() -> void:
	for kind in ["crouch","sidestep"]:
		for suffix in ["enter","hold","exit"]:
			var state := CombatState.new()
			state.posture = kind+"_"+suffix
			state.posture_time = 0.04
			state.advance(0.01,{"knife":true,"gun":true,"slash":-PI/2,kind:true})
			assert_eq(state.phase,"idle")
			assert_eq(state.action_id,0)
			assert_false(state.queued_knife.is_empty())
			assert_eq(state.posture,kind+"_exit")
			state.advance(0.13,{kind:true,"knife":true,"slash":PI/2})
			assert_eq(state.posture,"stand")
			assert_eq(state.phase,"knife_startup")
			assert_eq(state.slash_angle,-PI/2)
			state.advance(0.01,{kind:true})
			assert_eq(state.phase,"knife_startup","held dodge cannot cancel rise-cut")
			assert_eq(state.action_id,1)

func test_cancel_release_keeps_independent_held_crouch_without_buffer() -> void:
	var state := CombatState.new()
	state.posture = "crouch_hold"
	state.advance(0.01,{"crouch":true,"cancel_knife":true})
	assert_eq(state.posture,"crouch_hold")
	state.advance(0.01,{"crouch":true,"knife":true,"slash":0.0})
	assert_false(state.queued_knife.is_empty())
	assert_eq(state.posture,"crouch_exit")
	state.advance(0.13,{"cancel_knife":true})
	state.advance(0.5,{})
	assert_eq(state.action_id,0)
	assert_eq(state.phase,"idle")

func test_damage_stun_and_death_cannot_replay_a_crouched_release() -> void:
	for interruption in ["hit","stun","dead"]:
		var state := CombatState.new()
		state.posture = "crouch_hold"
		state.advance(0.01,{"knife":true,"slash":0.0})
		if interruption == "hit": state.receive_hit("gun")
		elif interruption == "stun": state.stun(0.1)
		else: state.health = 0
		state.advance(0.5,{})
		assert_true(state.queued_knife.is_empty(),interruption)
		assert_eq(state.posture,"stand",interruption)
		assert_eq(state.action_id,0,interruption)

func test_snapshot_carries_dodge_posture_and_gait_without_attack_buffer() -> void:
	var original := CombatState.new()
	original.posture = "crouch_hold"
	original.walk_distance = 32
	original.advance(0.01,{"knife":true,"slash":1.1})
	var copy := CombatState.new()
	copy.apply_snapshot(original.snapshot())
	assert_eq(copy.posture,original.posture)
	assert_almost_eq(copy.posture_time,original.posture_time,0.00001)
	assert_eq(copy.queued_knife,original.queued_knife)
	assert_eq(copy.walk_distance,32.0)
	copy.advance(0.13,{})
	assert_eq(copy.phase,"knife_startup")
	assert_eq(copy.action_id,1)

func test_horizontal_duck_covers_entry_and_return_until_standing() -> void:
	var state := CombatState.new()
	state.posture = "crouch_enter"
	state.posture_time = 0.005
	var before: Dictionary = state.snapshot()
	state.advance(0.01,{"crouch":true})
	assert_eq(DuelSimulation.duck_interval(before,state.snapshot(),0.01),Vector2(0,1))
	before = state.snapshot()
	state.advance(0.01,{"crouch":false})
	var window: Vector2 = DuelSimulation.duck_interval(before,state.snapshot(),0.01)
	assert_eq(window,Vector2(0,1))
	state.posture_time = 0.005
	before = state.snapshot()
	state.advance(0.01,{})
	window = DuelSimulation.duck_interval(before,state.snapshot(),0.01)
	assert_almost_eq(window.y,0.5,0.00001)
	assert_eq(state.posture,"stand")
	var pieces: Array[Vector2] = DuelSimulation.subtract_interval(Vector2(0,1),Vector2(0.3,0.7))
	assert_eq(pieces.size(),2)
	assert_lt(pieces[0].y,0.3)
	assert_gt(pieces[1].x,0.7)
