extends GutTest

func test_one_knife_kills_and_dead_cannot_attack() -> void:
	var state := CombatState.new()
	assert_eq(state.receive_hit("knife", -10, 0), "hit")
	assert_eq(state.health, 0)
	assert_eq(state.advance(1, {"knife": true}), [])
	assert_eq(state.phase, "dead")

func test_two_bullets_kill_and_stance_never_blocks_bullet() -> void:
	var state := CombatState.new()
	assert_eq(state.receive_hit("gun", 10, 0), "hit")
	assert_eq(state.health, 1)
	assert_eq(state.receive_hit("gun", 10, 0), "hit")
	assert_eq(state.health, 0)

func test_wounded_player_still_dies_to_one_knife() -> void:
	var state := CombatState.new()
	state.receive_hit("gun", -10, 0)
	state.advance(0.21, {})
	state.receive_hit("knife", -10, 0)
	assert_eq(state.health, 0)

func test_body_contact_is_damage_even_if_legacy_band_matches() -> void:
	for band in 3:
		var state := CombatState.new()
		state.stance = band
		assert_true(state.can_guard())
		assert_eq(state.receive_hit("knife",10,0,band),"hit")
		assert_eq(state.health,0)

func test_guard_eligibility_is_separate_from_actual_blade_contact() -> void:
	var state := CombatState.new()
	state.advance(0.01,{"knife":true})
	assert_true(state.can_guard())
	state.advance(state.remaining+0.001,{})
	assert_false(state.can_guard())
	state.advance(CombatTuning.KNIFE_ACTIVE,{})
	assert_false(state.can_guard())
	state = CombatState.new()
	state.advance(0.01,{"gun":true})
	assert_false(state.can_guard())

func test_physical_block_response_cancels_startup_and_counter_is_consumed_once() -> void:
	var state := CombatState.new()
	state.advance(0.01,{"knife":true,"aim":0.0,"slash":0.0})
	var normal: float = state.startup_duration
	state.block_contact()
	assert_eq(state.phase,"block_recovery")
	assert_false(state.can_guard())
	state.advance(0.11,{})
	assert_eq(state.phase,"idle")
	state.guard_angle = 0.0
	state.advance(0.01,{"knife":true,"aim":0.0,"slash":0.0})
	assert_almost_eq(state.startup_duration,normal*0.75,0.001)
	assert_eq(state.counter_remaining,0.0)
	state.advance(1.0,{})
	state.guard_angle = 0.0
	state.advance(0.01,{"knife":true,"aim":0.0,"slash":0.0})
	assert_almost_eq(state.startup_duration,normal,0.001)

func test_block_release_waits_once_through_hitstop_and_snapshot_preserves_direction() -> void:
	var state := CombatState.new()
	state.block_contact(CombatTuning.SWORD_HITSTOP)
	state.advance(0.01,{"knife":true,"slash":-1.0})
	assert_eq(state.phase,"block_recovery")
	assert_eq(state.action_id,0)
	assert_eq(state.queued_knife["slash"],-1.0)
	assert_false(state.can_release_knife())
	var copy := CombatState.new()
	copy.apply_snapshot(state.snapshot())
	for actor in [state,copy]:
		actor.advance(0.16,{"knife":true,"slash":1.0})
		actor.advance(0.01,{"knife":true,"slash":1.0})
		assert_eq(actor.action_id,1)
		assert_eq(actor.slash_angle,-1.0)
		assert_true(actor.queued_knife.is_empty())
		actor.advance(0.6,{})
		assert_eq(actor.action_id,1)
	assert_eq(copy.snapshot(),state.snapshot())

func test_cancel_and_damage_cannot_replay_a_block_counter_release() -> void:
	for interruption in ["cancel","hit","stun"]:
		var state := CombatState.new()
		state.block_contact(CombatTuning.SWORD_HITSTOP)
		state.advance(0.01,{"knife":true,"slash":-1.0})
		if interruption == "cancel": state.advance(0.01,{"cancel_knife":true})
		elif interruption == "hit": state.receive_hit("gun")
		else: state.stun(0.10)
		state.advance(0.6,{})
		state.advance(0.01,{})
		assert_eq(state.action_id,0,interruption)
		assert_true(state.queued_knife.is_empty())

func test_expired_counter_does_not_accelerate_attack() -> void:
	var normal := CombatState.new()
	normal.advance(0.01,{"knife":true})
	var state := CombatState.new()
	state.block_contact()
	state.advance(0.46,{})
	state.advance(0.01,{"knife":true})
	assert_almost_eq(state.startup_duration,normal.startup_duration,0.001)

func test_action_locks_stance_and_knife_has_priority() -> void:
	var state := CombatState.new()
	state.advance(0.01, {"stance": 0, "knife": true, "gun": true})
	state.advance(0.01, {"stance": 2})
	assert_eq(state.phase, "knife_startup")
	assert_eq(state.action_stance, 0)
	assert_eq(state.stance, 0)

func test_new_attack_clears_contact_record_and_dead_state_cannot_attack() -> void:
	var state := CombatState.new()
	state.advance(0.01,{"knife":true})
	state.record_knife_contact(2)
	assert_true(state.hit_targets.has(2))
	state.advance(1.0,{})
	state.advance(0.01,{"knife":true})
	assert_false(state.hit_targets.has(2))
	state.receive_hit("knife")
	assert_eq(state.advance(1.0,{"knife":true}),[])

func test_six_bullets_never_reload_and_empty_gun_allows_knife() -> void:
	var state := CombatState.new()
	for index in 6:
		state.advance(0.01, {"gun": true})
		assert_eq(state.advance(0.45, {}), ["gun"])
		state.advance(0.76, {})
	assert_eq(state.ammo, 0)
	state.advance(10, {"gun": true})
	assert_eq(state.phase, "idle")
	assert_eq(state.ammo, 0)
	state.advance(0.01, {"knife": true})
	assert_eq(state.phase, "knife_startup")

func test_gun_warning_interval_and_no_queued_busy_request() -> void:
	var state := CombatState.new()
	state.advance(0.01, {"gun": true})
	assert_eq(state.advance(0.44, {"gun": true}), [])
	assert_eq(state.ammo, 6)
	assert_eq(state.advance(0.01, {}), ["gun"])
	state.advance(0.74, {})
	assert_eq(state.phase, "gun_recovery")
	state.advance(0.01, {"gun": true})
	assert_eq(state.phase, "idle")
	state.advance(0.01, {"gun": true})
	assert_eq(state.phase, "gun_startup")
	assert_eq(state.advance(0.44, {}), [])
	assert_eq(state.advance(0.01, {}), ["gun"])
	assert_eq(state.ammo, 4)

func test_bullet_interrupts_warning_without_consuming_ammo() -> void:
	var state := CombatState.new()
	state.advance(0.01, {"gun": true})
	state.receive_hit("gun", -10, 0)
	assert_eq(state.advance(1.0, {}), [])
	assert_eq(state.ammo, 6)

func test_snapshot_copies_stance_counter_and_shot_cooldown() -> void:
	var original := CombatState.new()
	original.stance = 2
	original.block_contact()
	var copy := CombatState.new()
	copy.apply_snapshot(original.snapshot())
	assert_eq(copy.snapshot(), original.snapshot())
func test_aim_is_continuous_and_turn_speed_is_bounded() -> void:
	var state := CombatState.new()
	state.advance(0.01,{"aim":0.37})
	assert_lt(absf(state.guard_angle),CombatTuning.BLADE_TURN_RATE*0.011)
	state.advance(0.5,{"aim":0.37})
	assert_almost_eq(state.guard_angle,0.37,0.001)
	state.advance(0.02,{"aim":0.51})
	assert_almost_eq(state.guard_angle,0.51,0.001)
	assert_ne(state.blade_angle,state.guard_angle)

func test_selection_duration_never_starts_an_attack_or_increases_speed() -> void:
	for held in [0.01,0.8,3.0]:
		var state := CombatState.new()
		state.advance(held,{"knife_hold":true,"aim":0.24})
		assert_eq(state.phase,"idle")
		assert_eq(state.action_id,0)
		assert_eq(state.movement_factor(),1.0)
		state.advance(0.01,{"knife":true,"slash":0.24})
		state.advance(state.remaining+0.001,{})
		assert_eq(state.phase,"knife_active")
		assert_eq(state.movement_factor(),0.8)

func test_selection_cancel_and_stale_hold_do_not_generate_attacks() -> void:
	var state := CombatState.new()
	state.advance(0.6,{"knife_hold":true})
	state.advance(0.01,{"cancel_knife":true})
	state.advance(0.5,{})
	assert_eq(state.phase,"idle")
	assert_eq(state.action_id,0)

func test_same_family_uses_source_motion_while_other_families_differ() -> void:
	var a := CombatState.new()
	var b := CombatState.new()
	a.advance(0.01,{"knife":true,"slash":0.14})
	b.advance(0.01,{"knife":true,"slash":0.41})
	a.advance(a.remaining+0.035,{})
	b.advance(b.remaining+0.035,{})
	assert_almost_eq(SwordMotion.sample(a)["angle"],SwordMotion.sample(b)["angle"],0.001)
	b.slash_angle = -PI/2
	assert_gt(absf(angle_difference(SwordMotion.sample(a)["angle"],SwordMotion.sample(b)["angle"])),0.1)

func test_selection_changes_ready_pose_and_release_locks_the_cut() -> void:
	var state := CombatState.new()
	state.advance(0.8,{"knife_hold":true,"aim":-PI/2})
	assert_eq(SwordMotion.sample(state)["animation"],"spr_phigh")
	assert_true(state.can_adjust_pose())
	state.advance(0.01,{"knife":true,"aim":PI/2,"slash":PI/2})
	assert_eq(SwordMotion.source_family(state.slash_angle),"spr_plow")
	assert_false(state.can_adjust_pose())
	state.advance(0.01,{"knife_hold":true,"slash":0.0})
	assert_almost_eq(state.slash_angle,PI/2,0.001)

func test_guard_coordinate_is_bounded_and_separate_from_source_blade_angle() -> void:
	var state := CombatState.new()
	state.advance(1.0,{"aim":-2.6})
	assert_almost_eq(state.guard_angle,-PI/2,0.001)
	assert_eq(SwordMotion.sample(state)["animation"],"spr_phigh")
	assert_ne(state.guard_angle,state.blade_angle)
	state.advance(1.0,{"aim":2.6})
	assert_almost_eq(state.guard_angle,PI/2,0.001)
	assert_eq(SwordMotion.sample(state)["animation"],"spr_plow")

func test_contact_hitstop_freezes_reaction_then_recoil_resumes() -> void:
	var state := CombatState.new()
	state.block_contact(CombatTuning.SWORD_HITSTOP)
	var before: Dictionary = SwordMotion.sample(state)
	state.advance(0.02,{"knife":true,"move":1.0})
	assert_eq(state.view_clock,0.0)
	assert_eq(state.remaining,CombatTuning.BLOCK_RECOVERY)
	assert_eq(state.movement_factor(),0.0)
	assert_eq(SwordMotion.sample(state)["animation"],before["animation"])
	var copy := CombatState.new()
	copy.apply_snapshot(state.snapshot())
	assert_eq(copy.snapshot(),state.snapshot())
	state.advance(0.04,{})
	assert_lt(state.remaining,CombatTuning.BLOCK_RECOVERY)
	assert_eq(state.hitstop_remaining,0.0)
