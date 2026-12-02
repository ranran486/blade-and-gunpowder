class_name ActionArt
extends RefCounted

const PATH: String = "res://assets/local_first_cut/action_art.json"
static var loaded: bool = false
static var frames: Dictionary = {}
static var pages: Dictionary = {}
static var cache: Dictionary = {}

static func texture(key: String) -> Texture2D:
	if not loaded:
		loaded = true
		if FileAccess.file_exists(PATH):
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
			frames = data.get("frames",{})
			frames.merge(data.get("echo_frames",{}))
	if not frames.has(key): return null
	if not cache.has(key):
		var rect: Array = frames[key]
		var page: int = int(rect[0])
		if not pages.has(page):
			var path: String = "res://assets/local_first_cut/action_art_%d.png"%page
			if not ResourceLoader.exists(path): return null
			pages[page] = load(path)
		var image := AtlasTexture.new()
		image.atlas = pages[page]; image.region = Rect2(rect[1],rect[2],64,64)
		cache[key] = image
	return cache[key]

static func selection(state: CombatState,velocity: float) -> Dictionary:
	if state.health <= 0 or state.phase.begins_with("gun") or state.phase in ["hurt","dead"] or state.posture != "stand": return {}
	var style: String = ""
	var amount: float = 0.0
	if state.contact_kind in ["block","clash","bind"]:
		var end: float = {"block":0.28,"clash":0.22,"bind":0.15}[state.contact_kind]
		if state.contact_age >= 0.05 and state.contact_age < end:
			var u: float = (state.contact_age-0.05)/(end-0.05)
			amount = sin(PI*u)*(1-0.3*u)
			style = state.contact_kind
			if style == "block": style = ("lowbrace" if SwordMotion.guard_family(state.guard_angle) == "spr_plow" else "brace") if state.contact_defender else "blocked"
	if style.is_empty() and state.cutting_bullet and state.phase.begins_with("knife"):
		style = "bullet%d"%CombatTuning.cut_family(state.slash_angle)
		if state.phase == "knife_startup": amount = smoothstep(0,1,1-state.remaining/maxf(state.startup_duration,0.001))
		elif state.phase == "knife_active": amount = 1
		else: amount = smoothstep(0,1,state.remaining/CombatTuning.knife_recovery(state.slash_angle))
	if style.is_empty() and state.step_kind == "back" and state.step_remaining > 0:
		style = "retreat"; amount = sin(PI*(1-state.step_remaining/CombatTuning.STEP_DURATION))
	if style.is_empty() and state.phase == "idle" and velocity*state.facing > 5:
		style = "approach"; amount = clampf(absf(velocity)/CombatTuning.WALK_SPEED,0,1)
	if style.is_empty() and state.phase == "knife_recovery" and state.hit_targets.is_empty():
		style = "whiff"; amount = sin(PI*(1-state.remaining/CombatTuning.knife_recovery(state.slash_angle)))
	var level: int = clampi(roundi(amount*6),0,6)
	if style.is_empty() or level == 0: return {}
	var pose: Dictionary = SwordMotion.sample(state,velocity)
	return {"key":"%s:%s:%d:%d"%[style,pose["animation"],pose["frame"],level],"pose":pose,"style":style}

static func apply(body: Sprite2D,blade: Sprite2D,state: CombatState,velocity: float,tint: Color) -> bool:
	var choice: Dictionary = selection(state,velocity)
	if choice.is_empty(): return false
	var image: Texture2D = texture(choice["key"])
	if image == null: return false
	var pose: Dictionary = choice["pose"]
	var name: String = pose["animation"]
	var source: Texture2D = ReferenceArt.texture("blade_"+name)
	if source == null: return false
	var info: Dictionary = ReferenceArt.manifest["sprites"][name]
	body.texture = image; body.hframes = 1; body.vframes = 1; body.frame = 0
	body.offset = Vector2(2,-23); body.material = null
	blade.texture = source; blade.hframes = int(info["frames"]); blade.vframes = 1; blade.frame = pose["frame"]
	blade.position = Vector2.ZERO
	blade.offset = Vector2(float(info["size"][0])/2-float(info["origin"][0]),float(info["size"][1])/2-float(info["origin"][1])-25)
	blade.scale = body.scale; blade.rotation = 0; blade.modulate = tint; blade.material = ReferenceArt.PALETTE_MATERIAL
	blade.show()
	return true
