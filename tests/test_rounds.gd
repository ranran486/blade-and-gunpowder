extends GutTest

func test_round_awards_one_point_and_starts_fresh_round() -> void:
	var rounds := RoundState.new()
	rounds.tick(0.01, [2, 0])
	assert_eq(rounds.scores, [1, 0])
	rounds.tick(0.01, [2, 0])
	assert_eq(rounds.scores, [1, 0])
	assert_true(rounds.tick(4.1, [2, 0]))
	assert_eq(rounds.round_id, 2)
	assert_eq(rounds.time_left, 60.0)

func test_two_wins_end_match() -> void:
	var rounds := RoundState.new()
	rounds.tick(0.01, [2, 0])
	rounds.tick(4.1, [2, 0])
	rounds.tick(0.01, [2, 0])
	assert_true(rounds.match_ended)
	assert_false(rounds.tick(2.0, [2, 0]))

func test_timeout_tie_does_not_award_point() -> void:
	var rounds := RoundState.new()
	rounds.tick(61, [2, 2])
	assert_eq(rounds.scores, [0, 0])
	assert_true(rounds.round_ended)

func test_timeout_compares_remaining_health() -> void:
	var rounds := RoundState.new()
	rounds.tick(61, [1, 2])
	assert_eq(rounds.scores, [0, 1])

func test_training_resets_target_without_scoring() -> void:
	var rounds := RoundState.new()
	rounds.tick(0.01, [2, 0], true)
	assert_true(rounds.tick(4.1, [2, 0], true))
	assert_eq(rounds.scores, [0, 0])

func test_simultaneous_death_is_unscored_draw() -> void:
	var rounds := RoundState.new()
	rounds.tick(0.01, [0, 0])
	assert_eq(rounds.scores, [0, 0])
	assert_true(rounds.round_ended)
