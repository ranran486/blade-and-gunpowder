extends GutTest

func test_free_touch_keeps_current_pose_and_attacks_only_on_release() -> void:
	var g := BladeGesture.new()
	assert_true(g.begin(1,g.center+Vector2(0,-45),0.35))
	assert_almost_eq(g.aim_angle,0.35,0.001)
	assert_true(g.finish(1,g.center+Vector2(0,-45)))
	assert_almost_eq(g.aim_angle,0.35,0.001)

func test_relative_vertical_drag_keeps_intermediate_angles() -> void:
	var g := BladeGesture.new()
	g.begin(1,g.center,0.2)
	g.drag(g.center+Vector2(0,-24))
	assert_almost_eq(g.aim_angle,0.2-22.0/36*(PI/2),0.001)
	assert_true(g.finish(1,g.center+Vector2(0,-24)))
	var last: float = g.aim_angle
	g.begin(2,g.center+Vector2(0,30),last)
	assert_almost_eq(g.aim_angle,last,0.001)

func test_horizontal_motion_and_small_jitter_do_not_change_pose() -> void:
	var g := BladeGesture.new()
	g.begin(1,g.center,-0.4)
	g.drag(g.center+Vector2(80,2))
	assert_almost_eq(g.aim_angle,-0.4,0.001)
	g.drag(g.center+Vector2(-100,-2))
	assert_almost_eq(g.aim_angle,-0.4,0.001)

func test_aim_clamps_and_release_keeps_direction() -> void:
	var g := BladeGesture.new()
	g.begin(1,g.center,0)
	g.drag(g.center+Vector2(0,-300))
	assert_almost_eq(g.aim_angle,-PI/2,0.001)
	g.finish(1,g.center+Vector2(0,300))
	assert_almost_eq(g.aim_angle,PI/2,0.001)

func test_free_drag_preserves_hold_until_release() -> void:
	var g := BladeGesture.new()
	g.begin(1,g.center,0)
	g.drag(g.attack_position())
	assert_eq(g.mode,"attack")
	assert_true(g.attack_pressed)
	assert_true(g.holding_attack)

func test_attack_selection_begins_on_press_and_release_requests_cut() -> void:
	var g := BladeGesture.new()
	assert_true(g.begin(1,g.attack_position(),0.3))
	assert_true(g.holding_attack)
	assert_true(g.finish(1,g.attack_position()+Vector2(200,0)))
	assert_false(g.holding_attack)
	assert_eq(g.finger,-1)

func test_held_attack_drag_changes_cut_without_releasing_outside_button() -> void:
	var g := BladeGesture.new()
	g.begin(1,g.attack_position(),0)
	g.drag(g.attack_position()+Vector2(0,-70))
	assert_true(g.holding_attack)
	assert_almost_eq(g.slash_angle,-PI/2,0.001)
	g.finish(1,g.attack_position()+Vector2(0,70))
	assert_almost_eq(g.slash_angle,PI/2,0.001)

func test_second_finger_cannot_steal_or_release_the_first() -> void:
	var g := BladeGesture.new()
	g.begin(1,g.attack_position(),0)
	assert_false(g.begin(2,g.center,0))
	assert_false(g.finish(2,g.attack_position()))
	assert_eq(g.finger,1)
	assert_true(g.holding_attack)

func test_blocked_press_does_not_turn_into_attack_when_idle_returns() -> void:
	var g := BladeGesture.new()
	assert_false(g.begin(1,g.attack_position(),0,false))
	assert_eq(g.mode,"blocked")
	g.drag(g.attack_position()+Vector2(0,-60),true)
	assert_false(g.holding_attack)
	assert_false(g.finish(1,g.attack_position(),false,true))

func test_busy_aim_rebases_instead_of_storing_a_future_jump() -> void:
	var g := BladeGesture.new()
	g.begin(1,g.center,0)
	g.drag(g.center+Vector2(0,-100),false)
	assert_eq(g.aim_angle,0.0)
	g.drag(g.center+Vector2(0,-104),true)
	assert_almost_eq(g.aim_angle,-2.0/36*(PI/2),0.001)

func test_cancel_clears_owner_and_hold() -> void:
	var g := BladeGesture.new()
	g.begin(1,g.attack_position(),0)
	g.cancel()
	assert_eq(g.finger,-1)
	assert_false(g.holding_attack)
	assert_false(g.finish(1,g.attack_position()))

func test_free_area_excludes_left_hud_and_gun_and_follows_widescreen() -> void:
	var g := BladeGesture.new()
	for point in [Vector2(321,49),Vector2(400,200),Vector2(630,240)]: assert_true(g.contains_point(point))
	for point in [Vector2(319,200),Vector2(600,20),g.gun_position,Vector2(641,200)]: assert_false(g.contains_point(point))
	g.screen_size = Vector2(800,360)
	g.gun_position += Vector2(160,0)
	assert_false(g.contains_point(Vector2(399,180)))
	assert_true(g.contains_point(Vector2(790,180)))
	assert_false(g.contains_point(g.gun_position))

func test_reversing_at_limit_responds_without_repaying_overshoot() -> void:
	var g := BladeGesture.new()
	g.begin(1,Vector2(420,200),0)
	g.drag(Vector2(420,-100))
	assert_eq(g.aim_angle,-PI/2)
	g.drag(Vector2(420,-98))
	assert_gt(g.aim_angle,-PI/2)
	assert_almost_eq(g.aim_angle,-PI/2+2.0/36*PI/2,0.0001)

func test_small_samples_accumulate_and_ui_size_does_not_change_sensitivity() -> void:
	var g := BladeGesture.new()
	g.layout_scale = 1.3
	g.begin(1,Vector2(420,200),0)
	for y in range(199,175,-1): g.drag(Vector2(420,y))
	assert_almost_eq(g.aim_angle,-22.0/36*PI/2,0.0001)
	var resized := BladeGesture.new()
	resized.screen_size = Vector2(1280,720)
	resized.begin(1,Vector2(840,400),0)
	resized.drag(Vector2(840,352))
	assert_almost_eq(resized.aim_angle,g.aim_angle,0.0001)

func test_canceled_release_does_not_request_a_cut() -> void:
	var gesture := BladeGesture.new()
	gesture.begin(1,gesture.attack_position(),0)
	assert_false(gesture.finish(1,gesture.attack_position(),true))
