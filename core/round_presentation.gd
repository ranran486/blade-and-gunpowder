class_name RoundPresentation
extends RefCounted

# Cosmetic randomness never consumes the global RNG used by combat/AI.
var rng := RandomNumberGenerator.new()
var pending: bool = false

func _init() -> void:
	rng.randomize()

func observe_death(health: Array[int]) -> void:
	if health[0] <= 0 or health[1] <= 0: pending = true

func clear() -> void:
	pending = false

func preview(current_map: int,current_look: String,available_looks: Array,ai_present: bool) -> Dictionary:
	var saved_state: int = rng.state
	var saved_pending: bool = pending
	var selection: Dictionary = consume(current_map,current_look,available_looks,ai_present)
	rng.state = saved_state; pending = saved_pending
	return selection

func consume(current_map: int,current_look: String,available_looks: Array,ai_present: bool) -> Dictionary:
	if not pending: return {}
	pending = false
	var maps: Array[int] = []
	for index in MapCatalog.entries.size():
		if index != current_map: maps.append(index)
	var result: Dictionary = {"map":current_map}
	if not maps.is_empty(): result["map"] = maps[rng.randi_range(0,maps.size()-1)]
	if ai_present:
		var candidates: Array[String] = []
		for value in available_looks:
			if value is String and value != current_look and (WardrobeArt.valid_id(value) != "current" or (WardrobeArt.public_only() and value == "current")): candidates.append(value)
		if not candidates.is_empty(): result["look"] = candidates[rng.randi_range(0,candidates.size()-1)]
	return result
