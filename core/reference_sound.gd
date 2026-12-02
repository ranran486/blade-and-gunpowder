class_name ReferenceSound
extends RefCounted

static var streams: Dictionary = {}
const CUSTOM: Dictionary = {"fire":"revolver_fire","cut":"bullet_shatter","reflect":"bullet_reflect","block":"blade_block","clash":"blade_clash","bind":"blade_bind"}

static func prewarm() -> void:
	for result in CUSTOM: stream({"result":result})
	for name in ["s_swing","s_dodge","s_footstep","s_fall","s_fall2","s_sworddrop","s_score","s_counter","s_block","s_parry","s_parry2","s_kill","s_kill2","s_blood","s_blood2"]:
		var path: String = ReferenceArt.ROOT+name+".ogg"
		if not streams.has(name) and ResourceLoader.exists(path): streams[name] = load(path)

static func name_for(event: Dictionary) -> String:
	if CUSTOM.has(event.get("result","")): return CUSTOM[event["result"]]
	var alternate: bool = int(event.get("event",0))%2 == 0
	match String(event.get("result","")):
		"swing": return "s_swing"
		"dodge": return "s_dodge"
		"step": return "s_footstep"
		"fall": return "s_fall2" if alternate else "s_fall"
		"sword_drop": return "s_sworddrop"
		"score": return "s_score"
		"counter": return "s_counter"
		"block": return "s_block"
		"clash": return "s_parry2" if alternate else "s_parry"
		"bind","cut": return "s_parry"
		"sever": return "s_kill2" if alternate else "s_kill"
		"corpse_hit": return "s_blood2" if alternate else "s_blood"
		"hit": return ("s_kill2" if alternate else "s_kill") if event.get("kind","") == "knife" else "s_blood"
	return ""

static func stream(event: Dictionary) -> AudioStream:
	var name: String = name_for(event)
	if name.is_empty(): return null
	if not streams.has(name):
		var path: String = "res://assets/audio/"+name+".wav" if CUSTOM.values().has(name) else ReferenceArt.ROOT+name+".ogg"
		if not ResourceLoader.exists(path): return null
		streams[name] = load(path)
	return streams[name]
