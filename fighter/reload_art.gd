class_name ReloadArt
extends RefCounted

const ROOT := "res://assets/local_first_cut/"
static var atlas: Texture2D
static var cache: Dictionary = {}

static func apply(sprite: Sprite2D,state: CombatState,tint: Color) -> bool:
	ReloadMotion.ensure_loaded()
	if ReloadMotion.frames.size()!=121 or not ResourceLoader.exists(ROOT+"reload_atlas.png"): return false
	if atlas == null: atlas = load(ROOT+"reload_atlas.png")
	var index: int = ReloadMotion.index_at(state.reload_clock)
	if not cache.has(index):
		var image := AtlasTexture.new()
		var rect: Array = ReloadMotion.frames[index]["rect"]
		image.atlas = atlas; image.region = Rect2(rect[0],rect[1],rect[2],rect[3])
		cache[index] = image
	configure(sprite,cache[index],state,tint)
	return true

static func configure(sprite: Sprite2D,image: Texture2D,state: CombatState,tint: Color) -> void:
	sprite.texture = image; sprite.hframes = 1; sprite.vframes = 1; sprite.frame = 0
	sprite.position = Vector2.ZERO; sprite.offset = Vector2(2,-19)
	sprite.scale = Vector2(CombatTuning.FIGHTER_SCALE*state.facing,CombatTuning.FIGHTER_SCALE)
	sprite.rotation = 0; sprite.material = null; sprite.modulate = tint; sprite.show()

static func show_sheath(sprite: Sprite2D,state: CombatState,pose: Dictionary,tint: Color) -> void:
	if state.health<=0 or state.phase=="reload" or not ResourceLoader.exists(ROOT+"reload_sheath.png"): return
	var key: String = "holster_%s_%d"%[pose["animation"],pose["frame"]]
	GunArt.texture(key)
	var attachment: Dictionary = GunArt.frames.get(key,{}).get("attachment",{})
	if attachment.is_empty(): return
	configure(sprite,load(ROOT+"reload_sheath.png"),state,tint)
	var p: Array = attachment["position"]
	sprite.position = Vector2(float(p[0])*state.facing,float(p[1])-6)*CombatTuning.FIGHTER_SCALE
