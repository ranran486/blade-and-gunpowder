class_name FirearmIcon
extends RefCounted

static var cache: Dictionary = {}

static func texture(appearance: String = "current") -> Texture2D:
	var id: String = WardrobeArt.valid_id(appearance)
	if cache.has(id): return cache[id]
	var source: Texture2D = WardrobeArt.raw_texture("death_G03_held_gun",id)
	if cache.size() >= 2: cache.erase(cache.keys()[0])
	if source == null or source.get_width() < 81 or source.get_height() < 45:
		cache[id] = null
		return null
	var image := AtlasTexture.new()
	image.atlas = source
	# Native first-frame gun-only pixels; no body, hand, or source texture edits.
	image.region = Rect2(70,39,11,6)
	cache[id] = image
	return image
