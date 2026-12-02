class_name DeathAnimation
extends RefCounted

const PATH := "res://assets/local_first_cut/death_art.json"
static var data: Dictionary = {}
static var loaded: bool = false

static func load_data() -> Dictionary:
	if not loaded:
		loaded = true
		if FileAccess.file_exists(PATH): data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return data

static func clip(key: String) -> Dictionary:
	return load_data().get("clips",{}).get(key,{})

static func holding_gun(state: CombatState) -> bool:
	if not state.phase.begins_with("gun"): return false
	if state.phase == "gun_startup": return state.gun_clock >= 0.23
	return state.gun_queued or state.gun_clock-state.gun_last_fire < 0.57

static func describe(kind: String, point: Vector2, target: Fighter, direction: Vector2, knife: Dictionary = {}) -> Dictionary:
	var pose: Dictionary = SwordMotion.sample(target.combat,target.velocity.x)
	var local: Vector2 = (point-target.position)*Vector2(target.combat.facing,1)
	var held: bool = holding_gun(target.combat)
	var spec: Dictionary = knife.duplicate(true)
	var id: String
	if kind == "gun":
		var bounds: Rect2 = CutDamage.pose_bounds(pose)
		var height: float = (local.y-bounds.position.y)/bounds.size.y
		var part: String = "head" if height < 0.22 else ("leg" if height > 0.70 else "torso")
		spec = CutDamage.plan(local,part,0.0,0.0,pose,1 if direction.x > 0 else -1)
		# Bullets never select the native amputation variants. Facing and the
		# incoming vector determine front/back, independently of player index.
		if part == "head": id = "G02"
		elif part == "leg": id = "G04"
		elif held and direction.x*target.combat.facing > 0: id = "G05"
		elif height >= 0.52: id = "G03"
		else: id = "G06" if held else "G01"
	else:
		if spec.is_empty(): spec = CutDamage.plan(local,CutDamage.region(local,pose),0,0,pose,1 if direction.x > 0 else -1)
		var number: String = {"spr_pdie":"01","spr_pdie2":"02","spr_pdie3":"03","spr_pdie4":"04","spr_pdie5":"05","spr_pdie6":"06"}.get(spec["animation"],"01")
		id = ("H" if held else "S")+number
	spec.merge({"animation_id":id,"clip":id+("_held" if held else "_holstered"),"cause":kind,"gun_held":held,"gun_phase":target.combat.phase,"gun_clock":target.combat.gun_clock,"gun_last_fire":target.combat.gun_last_fire,"impact_direction":direction.normalized()},true)
	if held and spec["mode"] == "split" and load_data().has("impact_grips"):
		var key: String = GunMotion.sample(target.combat)["key"]
		var index: int = int(key.get_slice("_",key.get_slice_count("_")-1))
		if key.begins_with("fire"): index += 20 if key.begins_with("fire_stand") else 16
		var grip: Array = data["impact_grips"][index]
		spec["pose_animation"] = "death_impact"; spec["pose_frame"] = index
		spec["gun_grip"] = Vector2(float(grip[0])*target.combat.facing,float(grip[1])-25)*CombatTuning.FIGHTER_SCALE
	return spec

static func pair(spec: Dictionary, id: String, right: bool) -> void:
	spec["duel_id"] = id
	# Keep head/leg/back wounds and their corresponding anatomy. The pair
	# study supplies its second fall only for a frontal, held torso hit.
	if right and spec["animation_id"] in ["G03","G06"] and spec.get("gun_held",false):
		spec["clip"] = id+"_right_held"
