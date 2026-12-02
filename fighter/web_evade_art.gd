class_name WebEvadeArt
extends RefCounted

const PATH: String = "res://assets/local_first_cut/web_evade.json"
static var data: Dictionary = {}
static var loaded: bool = false
static var pages: Dictionary = {}
static var cache: Dictionary = {}

static func ensure_loaded() -> void:
	if loaded: return
	loaded = true
	if FileAccess.file_exists(PATH): data = JSON.parse_string(FileAccess.get_file_as_string(PATH))

static func strength(state: CombatState) -> float:
	if state.phase == "knife_startup": return smoothstep(0,1,1-state.remaining/maxf(state.startup_duration,0.001))
	if state.phase == "knife_active": return 1.0
	if state.phase == "knife_recovery": return smoothstep(0,1,state.remaining/CombatTuning.knife_recovery(state.slash_angle))
	return 0.0

static func selection(state: CombatState,moving: float = 0) -> Dictionary:
	ensure_loaded()
	if data.is_empty() or not state.cutting_bullet or state.health <= 0 or not state.phase.begins_with("knife") or state.posture != "stand": return {}
	var pose: Dictionary = SwordMotion.sample(state,moving)
	var amount: float = strength(state)
	var base: String = "%d:%s:%d:%d"%[CombatTuning.cut_family(state.slash_angle),pose["animation"],pose["frame"],pose["slash_frame"] if state.phase == "knife_active" else -1]
	var key: String = "%s:%d"%[base,clampi(roundi(amount*int(data["levels"])),0,int(data["levels"]))]
	if not data["frames"].has(key): return {}
	return {"key":key,"echo":base,"amount":amount}

static func texture(key: String,echo: bool = false) -> Texture2D:
	ensure_loaded()
	var entries: Dictionary = data.get("echoes" if echo else "frames",{})
	if not entries.has(key): return null
	var cache_key: String = ("echo:" if echo else "pose:")+key
	if not cache.has(cache_key):
		var rect: Array = entries[key]
		var page: int = int(rect[0])
		if not pages.has(page):
			var path: String = "res://assets/local_first_cut/web_evade_%d.png"%page
			if not ResourceLoader.exists(path): return null
			pages[page] = load(path)
		var image := AtlasTexture.new()
		image.atlas = pages[page]
		image.region = Rect2(rect[1],rect[2],rect[3],rect[4]) if rect.size() >= 7 else Rect2(rect[1],rect[2],112,88)
		cache[cache_key] = image
	return cache[cache_key]

static func frame_offset(key: String,echo: bool = false) -> Vector2:
	var rect: Array = data.get("echoes" if echo else "frames",{}).get(key,[])
	if rect.size() < 7: return Vector2(2,-11)
	return Vector2(float(rect[3])*0.5-float(rect[5]),float(rect[4])*0.5-float(rect[6]))

static func apply(body: Sprite2D,echo: Sprite2D,state: CombatState,moving: float) -> bool:
	var choice: Dictionary = selection(state,moving)
	if choice.is_empty(): return false
	var image: Texture2D = texture(choice["key"])
	if image == null: return false
	body.texture = image; body.hframes = 1; body.vframes = 1; body.frame = 0
	body.offset = frame_offset(choice["key"]); body.material = null
	echo.texture = texture(choice["echo"],true)
	echo.transform = body.transform; echo.offset = frame_offset(choice["echo"],true)
	echo.visible = choice["amount"] > 0.05 and echo.texture != null
	return true
