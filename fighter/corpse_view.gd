class_name CorpseView
extends Node2D

const MASK_SHADER = preload("res://fighter/corpse_mask.gdshader")
var textures: Dictionary = {} # Active ID -> reusable sprite slot.
var drawn: Dictionary = {}
var slots: Array[Dictionary] = []
var body: CorpseBody
var white: ImageTexture
var warmup: Sprite2D

func _ready() -> void:
	CorpseGeometry.prewarm()
	var tiny := Image.create_empty(1,1,false,Image.FORMAT_RGBA8)
	tiny.fill(Color.WHITE)
	white = ImageTexture.create_from_image(tiny)
	for index in CorpseBody.MAX_PARTS:
		var image := Image.create_empty(CorpseGeometry.max_size.x,CorpseGeometry.max_size.y,false,Image.FORMAT_RGBA8)
		var mask: ImageTexture = ImageTexture.create_from_image(image)
		var sprite := Sprite2D.new()
		sprite.centered = false; sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var material := ShaderMaterial.new()
		material.shader = MASK_SHADER
		material.set_shader_parameter("part_mask",mask)
		sprite.material = material; sprite.hide(); add_child(sprite)
		slots.append({"sprite":sprite,"material":material,"mask":mask,"image":image,"key":"","used":false})
	# Submit the material during the initial arena draw, before the first death.
	warmup = Sprite2D.new()
	warmup.texture = white; warmup.material = slots[0]["material"]
	warmup.modulate.a = 0.001
	add_child(warmup)
	RenderingServer.frame_post_draw.connect(warmup.queue_free,CONNECT_ONE_SHOT)

func reset() -> void:
	for slot in slots: slot["sprite"].hide(); slot["used"] = false; slot["key"] = ""
	textures.clear(); drawn.clear(); body = null
	visible = is_instance_valid(warmup)
	queue_redraw()

func upload_mask(slot: Dictionary,part: Dictionary,appearance_id: String = "current") -> void:
	var w: int = body.part_width(part)
	var h: int = body.part_height(part)
	var data := PackedByteArray()
	data.resize(CorpseGeometry.max_size.x*CorpseGeometry.max_size.y*4)
	var bits: PackedByteArray = PackedByteArray(part["mask"]).decompress(ceili(float(w*h)/8),FileAccess.COMPRESSION_DEFLATE)
	var original: Dictionary = CorpseGeometry.get_frame(part["animation"],part["frame"])
	var full_bits: PackedByteArray = PackedByteArray(original["body"]["mask"]).decompress(ceili(float(w*h)/8),FileAccess.COMPRESSION_DEFLATE)
	for pixel in body.pixels(part):
		var x: int = pixel%w; var y: int = pixel/w
		var at: int = (y*CorpseGeometry.max_size.x+x)*4
		data[at] = 255; data[at+3] = 255
		for offset in [-1,1,-w,w]:
			if offset == -1 and x == 0 or offset == 1 and x == w-1: continue
			var other: int = pixel+offset
			if other < 0 or other >= w*h: continue
			if full_bits[other>>3] & (1 << (other&7)) and not bits[other>>3] & (1 << (other&7)):
				data[at+1] = 255
				var inside: int = pixel-offset
				if inside >= 0 and inside < w*h and bits[inside>>3] & (1 << (inside&7)):
					data[(inside/w*CorpseGeometry.max_size.x+inside%w)*4+2] = 255
	# Decorations inherit the closest baseline body pixel's ownership for display only.
	# The authoritative masks, mass, supports and hit geometry remain untouched.
	if appearance_id != "current":
		for owner in WardrobeArt.decoration_owners(String(part["animation"]),int(part["frame"]),appearance_id):
			if bits[owner.y>>3] & (1 << (owner.y&7)):
				var at: int = (owner.x/w*CorpseGeometry.max_size.x+owner.x%w)*4
				data[at] = 255; data[at+3] = 255
	slot["image"].set_data(CorpseGeometry.max_size.x,CorpseGeometry.max_size.y,false,Image.FORMAT_RGBA8,data)
	slot["mask"].update(slot["image"])
	slot["material"].set_shader_parameter("mask_extent",Vector2(w,h)/Vector2(CorpseGeometry.max_size))

func refresh(value: CorpseBody,tint: Color,delta: float,interpolate: bool,appearance_id: String = "current") -> void:
	if value.parts.is_empty(): reset(); return
	body = value; show(); modulate = Color.WHITE
	var active: Dictionary = {}
	for part in body.parts: active[part["id"]] = true
	for id in textures.keys():
		if active.has(id): continue
		textures[id]["sprite"].hide(); textures[id]["used"] = false; textures[id]["key"] = ""
		textures.erase(id); drawn.erase(id)
	for part in body.parts:
		var id: int = part["id"]
		if not textures.has(id):
			for slot in slots:
				if slot["used"]: continue
				textures[id] = slot; slot["used"] = true; break
		if not textures.has(id): continue
		var slot: Dictionary = textures[id]
		var key: String = appearance_id+":"+str(part["animation"])+":"+str(part["frame"])+":"+str(hash(part["mask"]))
		var sprite: Sprite2D = slot["sprite"]
		sprite.modulate = Color.WHITE if part["role"] == "weapon" else tint
		if slot["key"] != key:
			var whole: bool = part.get("whole",false)
			var name: String = ("blade_" if part["role"] == "weapon" else "body_")+String(part["animation"]) if whole else String(part["animation"])
			sprite.texture = WardrobeArt.raw_texture(name,appearance_id)
			var w: int = body.part_width(part); var h: int = body.part_height(part)
			sprite.region_enabled = true; sprite.region_rect = ReferenceArt.frame_rect(part["animation"],int(part["frame"]),w,h)
			var material: ShaderMaterial = slot["material"]
			var rect: Rect2 = sprite.region_rect
			material.set_shader_parameter("atlas_rect",Vector4(rect.position.x/sprite.texture.get_width(),rect.position.y/sprite.texture.get_height(),rect.size.x/sprite.texture.get_width(),rect.size.y/sprite.texture.get_height()))
			material.set_shader_parameter("whole",whole)
			if not whole: upload_mask(slot,part,appearance_id)
			material.set_shader_parameter("wetness",0.45 if part.get("seam",false) else (0.35 if String(part.get("animation","")).begins_with("spr_pdie") else 0.0))
			material.set_shader_parameter("wound_uv",part.get("wound_uv",Vector2(0.5,0.0)))
			slot["key"] = key
		if not drawn.has(id) or not interpolate or part.get("ground_anchor",false) or not String(part.get("collapse_animation","")).is_empty():
			drawn[id] = {"position":part["position"],"rotation":part["rotation"]}
		else:
			drawn[id]["position"] = Vector2(drawn[id]["position"]).lerp(part["position"],minf(1,delta*25))
			drawn[id]["rotation"] = lerp_angle(drawn[id]["rotation"],part["rotation"],minf(1,delta*25))
		# Rounding a fractional centre before subtracting its source pivot can
		# lift a planted sprite by one pixel. The anchored source origin is exact.
		sprite.position = Vector2(drawn[id]["position"]) if part.get("ground_anchor",false) else Vector2(drawn[id]["position"]).round()
		sprite.rotation = drawn[id]["rotation"]
		sprite.scale = Vector2(body.facing,1)*CombatTuning.FIGHTER_SCALE; sprite.offset = -Vector2(part["pivot"])
		sprite.show()
	queue_redraw()

func _draw() -> void:
	if body == null: return
	for part in body.parts:
		var center: Vector2 = drawn.get(part["id"],part)["position"]
		var spread: float = clampf(sqrt(float(part["mass"]))*14,4,28)
		var visibility: float = clampf(1.0+center.y/130,0.15,1.0)
		draw_style_box(shadow_style(),Rect2(center.x-spread,-1,spread*2,3*visibility))

static var shadow: StyleBoxFlat
static func shadow_style() -> StyleBoxFlat:
	if shadow == null:
		shadow = StyleBoxFlat.new(); shadow.bg_color = Color(0.04,0.03,0.03,0.22)
		shadow.set_corner_radius_all(3)
	return shadow
