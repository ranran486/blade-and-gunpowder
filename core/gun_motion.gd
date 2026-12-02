class_name GunMotion
extends RefCounted

# Indices match the approved, locally baked 0.25 character sample.
static func sample(state: CombatState) -> Dictionary:
	if state.phase == "gun_startup":
		var times: Array[float] = [0.0,0.07,0.14,0.23,0.31,0.38]
		var index: int = 0
		for n in times.size():
			if state.gun_clock >= times[n]-0.000001: index = n
		var sources: Array[String] = ["spr_pmid","spr_pmidlow","spr_pdodge2","spr_pdodge2","spr_pdodge2","spr_pdodge2"]
		return {"key":"base_%d"%index,"animation":sources[index],"frame":2 if index == 5 else 0}
	var age: float = maxf(0.0,state.gun_clock-state.gun_last_fire)
	if state.gun_sidestep() or state.gun_queued or age < CombatTuning.GUN_HOLSTER_START:
		var recoil: int = 0 if age < 0.03 else (1 if age < 0.07 else (2 if age < 0.11 else 3))
		var sideways: bool = state.gun_sidestep()
		return {"key":("fire_%d_%d" if sideways else "fire_stand_%d_%d")%[roundi(rad_to_deg(state.gun_angle)),recoil],"animation":"spr_pdodge2","frame":2 if sideways else 1}
	var index: int = 10
	for entry in [[0.27,11],[0.37,12],[0.47,13],[0.57,14],[0.65,15]]:
		if age >= float(entry[0])-0.000001: index = int(entry[1])
	return {"key":"base_%d"%index,"animation":"spr_pmidlow" if index == 15 else "spr_pdodge2","frame":1 if index == 10 else 0}

static func muzzle(state: CombatState) -> Vector2:
	# Exactly the pixel pivot/rotation formula used by the approved frame baker.
	var angle: float = state.gun_angle
	var pixel := Vector2(10+roundf(9*cos(angle)+sin(angle)),2+roundf(9*sin(angle)-cos(angle)))
	return Vector2(pixel.x*state.facing,pixel.y-25)*CombatTuning.FIGHTER_SCALE
