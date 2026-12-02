class_name GunArt
extends RefCounted

const ROOT: String = "res://assets/local_first_cut/"
static var initialized: bool = false
static var atlas: Texture2D
static var frames: Dictionary = {}
static var cache: Dictionary = {}

static func texture(key: String) -> Texture2D:
	if not initialized:
		initialized = true
		if FileAccess.file_exists(ROOT+"gun_atlas.json") and ResourceLoader.exists(ROOT+"gun_atlas.png"):
			frames = JSON.parse_string(FileAccess.get_file_as_string(ROOT+"gun_atlas.json"))["frames"]
			atlas = load(ROOT+"gun_atlas.png")
	if not frames.has(key): return null
	if not cache.has(key):
		var rect: Array = frames[key]["rect"]
		var image := AtlasTexture.new()
		image.atlas = atlas
		image.region = Rect2(rect[0],rect[1],rect[2],rect[3])
		cache[key] = image
	return cache[key]

static func show_frame(sprite: Sprite2D, key: String, state: CombatState, tint: Color) -> bool:
	var image: Texture2D = texture(key)
	if image == null: return false
	sprite.texture = image; sprite.hframes = 1; sprite.vframes = 1; sprite.frame = 0
	sprite.position = Vector2.ZERO
	sprite.offset = Vector2(2,-19)
	sprite.scale = Vector2(CombatTuning.FIGHTER_SCALE*state.facing,CombatTuning.FIGHTER_SCALE)
	sprite.rotation = 0.0; sprite.modulate = tint
	sprite.show()
	return true
