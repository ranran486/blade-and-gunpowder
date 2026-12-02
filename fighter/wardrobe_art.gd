class_name WardrobeArt
extends RefCounted

const ROOT := "res://assets/local_first_cut/wardrobe/"
const ORIGINAL_IDS := ["orig_cyber","orig_western","orig_ronin","orig_wasteland","orig_gothic"]
const ORIGINAL_TITLES := ["赛博机能 · 青线护具","西部 · 赭皮铜扣","浪人 · 靛衣赤绳","废土 · 苔布绑带","哥特 · 墨衣酒红"]
static var data: Dictionary = {}
static var loaded: bool = false
static var looks: Dictionary = {}

static func public_only() -> bool:
	return bool(ProjectSettings.get_setting("distribution/original_costumes_only",false))

static func selectable_ids() -> Array:
	if public_only(): return ["current"]+ORIGINAL_IDS
	return catalog().get("looks",{}).keys()

static func valid_id(value: Variant) -> String:
	if not value is String: return "current"
	if public_only() and value != "current" and value not in ORIGINAL_IDS: return "current"
	if value == "current": return value
	if value in ORIGINAL_IDS: return value
	var parts: PackedStringArray = value.split("_")
	if parts.size() != 4 or parts[0] != "fc": return "current"
	if not parts[1] in ["0","1","2","3","4"] or not parts[2] in ["0","1"] or not parts[3] in ["0","1"]: return "current"
	return value

static func catalog() -> Dictionary:
	if not loaded:
		loaded = true
		if FileAccess.file_exists(ROOT+"catalog.json"):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT+"catalog.json"))
			if parsed is Dictionary and parsed.get("version") == 1 and parsed.get("looks") is Dictionary: data = parsed
	return data

static func cache_for(id: String) -> Dictionary:
	if not looks.has(id):
		if looks.size() >= 2: looks.erase(looks.keys()[0])
		looks[id] = {}
	return looks[id]

static func page_paths(id: String) -> Array[String]:
	var result: Array[String] = []
	if valid_id(id) == "current": return result
	var entries: Variant = catalog().get("looks",{})
	if not entries is Dictionary: return result
	var entry: Variant = entries.get(id,{})
	if not entry is Dictionary: return result
	var pages: Variant = entry.get("pages",[])
	if not pages is Array: return result
	for relative in pages.slice(0,2):
		if relative is String and relative.begins_with(id+"/") and not relative.contains("..") and not relative.contains(":") and not result.has(relative): result.append(relative)
	return result

static func resource(relative: String,id: String) -> Texture2D:
	if valid_id(id) == "current" or relative.contains("..") or relative.contains(":") or relative.begins_with("/") or not relative.begins_with(id+"/"): return null
	var cache: Dictionary = cache_for(id)
	if not cache.has(relative):
		cache[relative] = load(ROOT+relative) if ResourceLoader.exists(ROOT+relative) else null
	return cache[relative] as Texture2D

static func apply(sprite: Sprite2D,key: String,id: String) -> bool:
	if valid_id(id) == "current": return false
	var entries: Variant = catalog().get("looks",{})
	if not entries is Dictionary: return false
	var entry: Variant = entries.get(id,{})
	if not entry is Dictionary: return false
	var frames: Variant = entry.get("frames",{})
	if not frames is Dictionary: return false
	var rect: Variant = frames.get(key,[])
	var pages: Variant = entry.get("pages",[])
	if not rect is Array or rect.size() != 7 or not pages is Array: return false
	for number in rect:
		if not number is float and not number is int: return false
	var page: int = int(rect[0])
	if page < 0 or page >= pages.size() or not pages[page] is String: return false
	var texture: Texture2D = resource(pages[page],id)
	if texture == null: return false
	var area := Rect2(float(rect[1]),float(rect[2]),float(rect[3]),float(rect[4]))
	if area.size.x <= 0 or area.size.y <= 0 or not Rect2(Vector2.ZERO,texture.get_size()).encloses(area): return false
	var cache: Dictionary = cache_for(id)
	var cache_key: String = "frame:"+key
	if not cache.has(cache_key):
		var atlas := AtlasTexture.new()
		atlas.atlas = texture; atlas.region = area; atlas.filter_clip = true
		cache[cache_key] = atlas
	sprite.texture = cache[cache_key]; sprite.hframes = 1; sprite.vframes = 1; sprite.frame = 0
	sprite.offset = area.size*0.5-Vector2(float(rect[5]),float(rect[6]))
	return true

static func raw_texture(name: String,id: String) -> Texture2D:
	if name.begins_with("body_death_") and name != "body_death_impact": name = name.trim_prefix("body_")
	if valid_id(id) == "current": return ReferenceArt.texture(name)
	var image: Texture2D = resource(id+"/"+name+".png",id)
	var baseline: Texture2D = ReferenceArt.texture(name)
	return image if image != null and baseline != null and image.get_size() == baseline.get_size() else baseline

static func body_texture(name: String,id: String) -> Texture2D:
	return raw_texture(name if name.begins_with("body_") else "body_"+name,id)

static func decoration_owners(animation: String,frame: int,id: String) -> Array[Vector2i]:
	var cache: Dictionary = cache_for(id)
	var key: String = "owners:"+animation+":"+str(frame)
	if cache.has(key): return cache[key]
	var result: Array[Vector2i] = []
	var original: Dictionary = CorpseGeometry.get_frame(animation,frame)
	if original.is_empty() or original["body"].is_empty(): return result
	var w: int = original["width"]; var h: int = original["height"]
	var cosmetic: Texture2D = body_texture(animation,id)
	if cosmetic == null: return result
	var pixels: Image = cosmetic.get_image().get_region(ReferenceArt.frame_rect(animation,frame,w,h))
	var full_bits: PackedByteArray = PackedByteArray(original["body"]["mask"]).decompress(ceili(float(w*h)/8),FileAccess.COMPRESSION_DEFLATE)
	# Scan order preserves the previous nearest-pixel tie break exactly.
	var source_pixels: Array[int] = []
	for pixel in w*h:
		if full_bits[pixel>>3] & (1 << (pixel&7)): source_pixels.append(pixel)
	for pixel in w*h:
		if full_bits[pixel>>3] & (1 << (pixel&7)) or pixels.get_pixel(pixel%w,pixel/w).a == 0: continue
		var nearest: int = -1; var distance: int = 2147483647
		for candidate in source_pixels:
			var dx: int = pixel%w-candidate%w; var dy: int = pixel/w-candidate/w
			var squared: int = dx*dx+dy*dy
			if squared < distance: distance = squared; nearest = candidate
		if nearest >= 0: result.append(Vector2i(pixel,nearest))
	# Store with the same look cache as textures: changing looks evicts both.
	cache[key] = result
	return result

static func apply_gear(sprite: Sprite2D,kind: String,id: String) -> void:
	if not id in ORIGINAL_IDS or not sprite.visible: return
	if kind == "sheath":
		sprite.texture = raw_texture("reload_sheath",id)
	elif kind == "holster" and sprite.texture is AtlasTexture:
		var source: AtlasTexture = sprite.texture
		var rect: Rect2 = source.region
		var path: String = "%s/gear_holster_%d_%d_%d_%d.png"%[id,int(rect.position.x),int(rect.position.y),int(rect.size.x),int(rect.size.y)]
		var selected: Texture2D = resource(path,id)
		if selected != null and selected.get_size() == rect.size: sprite.texture = selected
