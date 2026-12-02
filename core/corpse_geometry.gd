class_name CorpseGeometry
extends RefCounted

const PATH := "res://assets/local_first_cut/corpse_profiles.json"
static var frames: Dictionary = {}
static var loaded: bool = false
static var max_size := Vector2i(1,1)

static func prewarm() -> void:
	if loaded: return
	loaded = true
	if not ReferenceArt.available(): return
	if not FileAccess.file_exists(PATH): return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if float(data.get("scale",0)) != CombatTuning.FIGHTER_SCALE: return
	if data.get("source_sha256","") != ReferenceArt.manifest.get("sha256",""): return
	var extra_path: String = "res://assets/local_first_cut/death_profiles.json"
	if FileAccess.file_exists(extra_path):
		var extra: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(extra_path))
		if extra.get("source_sha256","") == data["source_sha256"] and float(extra.get("scale",0)) == CombatTuning.FIGHTER_SCALE:
			data["profiles"].merge(extra["profiles"])
	for name in data["profiles"]:
		var profile: Dictionary = data["profiles"][name]
		var size_value := Vector2i(profile["size"][0],profile["size"][1])
		max_size = max_size.max(size_value)
		ReferenceArt.texture(name)
		ReferenceArt.texture("body_"+name); ReferenceArt.texture("blade_"+name)
		for index in profile["frames"].size():
			var result := {"width":size_value.x,"height":size_value.y,"origin":Vector2(profile["origin"][0],profile["origin"][1])}
			for role in ["body","weapon"]:
				var raw: Dictionary = profile["frames"][index][role]
				if raw.is_empty(): result[role] = {}; continue
				var polygon := PackedVector2Array()
				for p in raw["hull"]: polygon.append(Vector2(p[0],p[1]))
				result[role] = {"pixels":PackedInt32Array(raw["pixels"]),"pivot":Vector2(raw["pivot"][0],raw["pivot"][1]),"mass":float(raw["mass"]),"inertia":float(raw["inertia"]),"axis":float(raw["axis"]),"hull":polygon,"mask":Marshalls.base64_to_raw(raw["mask"])}
				for field in ["bounds","head"]:
					var rect: Array = raw.get(field,[0,0,0,0])
					result[role][field] = Rect2(rect[0],rect[1],rect[2],rect[3])
			frames[name+":"+str(index)] = result
	for name in ["spr_blood","spr_blood2","spr_blood3","spr_bloodgush"]: ReferenceArt.texture(name)

static func get_frame(name: String,index: int) -> Dictionary:
	prewarm()
	return frames.get(name+":"+str(index),{})
