class_name ReloadMotion
extends RefCounted

const PATH := "res://assets/local_first_cut/reload_atlas.json"
static var frames: Array = []
static var initialized: bool = false

static func ensure_loaded() -> void:
	if initialized: return
	initialized = true
	if not FileAccess.file_exists(PATH): return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	for row in data["frames"]:
		var boxes: Array[Rect2] = []
		for b in row["boxes"]: boxes.append(Rect2(b[0],b[1],b[2],b[3]))
		row["boxes"] = boxes
		row.merge(SwordGeometry.cache_body_rows(boxes))
		var body := PackedVector2Array()
		for p in row["body"]: body.append(Vector2(p[0],p[1]))
		row["body"] = body
		frames.append(row)

static func index_at(clock: float) -> int:
	return clampi(int(floor((clock+0.000001)*50)),0,120)

static func sample(state: RefCounted) -> Dictionary:
	ensure_loaded()
	var index: int = index_at(state.reload_clock)
	var row: Dictionary = frames[index] if frames.size()==121 else {}
	var animation: String = str(row.get("animation","spr_pdodge2"))
	var frame: int = int(row.get("frame",0))
	var native: Dictionary = SwordMotion.frame_profile(animation,frame)
	var knife: Array = row.get("knife",[0,0,0,1])
	return {"animation":animation,"frame":frame,"reload_frame":index,
		"grip":Vector2(float(knife[0]),float(knife[1])-25)*CombatTuning.FIGHTER_SCALE,
		"angle":deg_to_rad(float(knife[2])),"length":0.0,"radius":0.0,
		"body":row.get("body",native["body"]),"boxes":row.get("boxes",native["boxes"]),"distance_cache":row if row.has("distance_boxes") else native,
		"native":native,"facing":state.facing,"phase":"reload","linear_cut":false,
		"cut_animation":"spr_pmids","slash_index":0.0,"slash_frame":0,"cut_progress":0.0}
