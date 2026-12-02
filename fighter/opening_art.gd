class_name OpeningArt
extends RefCounted

static var atlas: Texture2D
static var frames: Array = []
static var cache: Dictionary = {}

static func apply(sprite: Sprite2D,state: CombatState,tint: Color,clock: float) -> bool:
	if atlas == null:
		if not FileAccess.file_exists(ReloadArt.ROOT+"opening_atlas.json") or not ResourceLoader.exists(ReloadArt.ROOT+"opening_atlas.png"): return false
		frames = JSON.parse_string(FileAccess.get_file_as_string(ReloadArt.ROOT+"opening_atlas.json"))["frames"]
		atlas = load(ReloadArt.ROOT+"opening_atlas.png")
	var index: int = clampi(int(floor((clock+0.000001)*50)),0,50)
	if frames.size()!=51: return false
	if not cache.has(index):
		var texture := AtlasTexture.new()
		var r: Array = frames[index]["rect"]
		texture.atlas = atlas; texture.region = Rect2(r[0],r[1],r[2],r[3])
		cache[index] = texture
	ReloadArt.configure(sprite,cache[index],state,tint)
	return true
