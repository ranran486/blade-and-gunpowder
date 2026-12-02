extends GutTest

func test_crouch_and_analog_axis_persist_without_replaying_release() -> void:
	var gate := CommandGate.new()
	assert_true(gate.accept(1,1,{"crouch":true,"move":0.35,"knife":true,"slash":0.6}))
	var command: Dictionary = gate.consume()
	assert_true(command["crouch"])
	assert_eq(command["move"],0.35)
	assert_true(command["knife"])
	command = gate.consume()
	assert_true(command["crouch"])
	assert_false(command["knife"])
	assert_false(gate.accept(1,2,{"crouch":"true"}))
	assert_true(gate.accept(1,2,{"crouch":false,"move":0.0,"cancel_knife":true}))
	command = gate.consume()
	assert_false(command["crouch"])
	assert_true(command["cancel_knife"])
	assert_false(gate.consume()["cancel_knife"])
	gate.reset(2)
	assert_false(gate.consume()["crouch"])

func test_duplicate_or_old_messages_cannot_replay_attacks() -> void:
	var gate := CommandGate.new()
	assert_true(gate.accept(1, 10, {"knife": true}))
	assert_true(bool(gate.consume()["knife"]))
	assert_false(gate.accept(1, 10, {"knife": true}))
	assert_false(gate.accept(1, 9, {"knife": true}))
	assert_false(bool(gate.consume()["knife"]))

func test_previous_round_is_rejected_after_reset() -> void:
	var gate := CommandGate.new()
	gate.reset(2)
	assert_false(gate.accept(1, 100, {"gun": true}))
	assert_true(gate.accept(2, 1, {"gun": true}))

func test_held_movement_persists_but_attack_edge_is_consumed_once() -> void:
	var gate := CommandGate.new()
	gate.accept(1, 1, {"move": 10.0, "stance": 2, "gun": true})
	var first: Dictionary = gate.consume()
	var second: Dictionary = gate.consume()
	assert_eq(first["move"], 1.0)
	assert_true(bool(first["gun"]))
	assert_false(bool(second["gun"]))
	assert_eq(second["stance"], 2)

func test_new_movement_does_not_erase_pending_attack() -> void:
	var gate := CommandGate.new()
	gate.accept(1, 1, {"knife": true})
	gate.accept(1, 2, {"move": -1.0})
	assert_true(bool(gate.consume()["knife"]))

func test_invalid_movement_does_not_poison_sequence() -> void:
	var gate := CommandGate.new()
	assert_false(gate.accept(1, 1, {"move": "wrong"}))
	assert_false(gate.accept(1, 1, {"move": INF}))
	assert_true(gate.accept(1, 1, {"move": 0.0}))

func test_invalid_stance_does_not_advance_sequence() -> void:
	var gate := CommandGate.new()
	assert_false(gate.accept(1, 1, {"stance": 3}))
	assert_false(gate.accept(1, 1, {"stance": "high"}))
	assert_true(gate.accept(1, 1, {"stance": 0}))

func test_attack_retains_its_stance_before_new_movement() -> void:
	var gate := CommandGate.new()
	gate.accept(1, 1, {"stance": 0, "knife": true})
	gate.accept(1, 2, {"stance": 2, "move": -1.0})
	assert_eq(gate.consume()["stance"], 0)
	assert_eq(gate.consume()["stance"], 2)

func test_continuous_aim_and_release_parameters_survive_later_input() -> void:
	var gate := CommandGate.new()
	assert_true(gate.accept(1,1,{"aim":0.27,"slash":-0.61,"knife":true,"knife_hold":true}))
	assert_true(gate.accept(1,2,{"aim":0.42,"slash":0.15,"knife_hold":false}))
	var attack: Dictionary = gate.consume()
	assert_eq(attack["aim"],0.27)
	assert_eq(attack["slash"],-0.61)
	assert_false(bool(attack["knife_hold"]))
	assert_eq(gate.consume()["aim"],0.42)

func test_nonfinite_angles_do_not_advance_sequence() -> void:
	var gate := CommandGate.new()
	assert_false(gate.accept(1,1,{"aim":NAN}))
	assert_false(gate.accept(1,1,{"slash":INF}))
	assert_false(gate.accept(1,1,{"aim":"left"}))
	assert_false(gate.accept(1,1,{"slash":2.0}))
	assert_true(gate.accept(1,1,{"aim":1.2,"slash":0.57}))

func test_rear_aim_is_rejected_without_consuming_sequence() -> void:
	var gate := CommandGate.new()
	assert_false(gate.accept(1,1,{"aim":2.0}))
	assert_true(gate.accept(1,1,{"aim":PI/2}))

func test_unheld_attack_keeps_its_original_angle_before_tick() -> void:
	var gate := CommandGate.new()
	gate.accept(1,1,{"knife":true,"knife_hold":false,"slash":-0.6})
	gate.accept(1,2,{"slash":0.6})
	assert_eq(gate.consume()["slash"],-0.6)
