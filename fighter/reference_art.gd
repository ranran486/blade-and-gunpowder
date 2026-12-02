class_name ReferenceArt
extends RefCounted

# Display complete, unchanged original animation frames; no detached blade transform.
const ROOT := "res://assets/local_first_cut/"
const SCALE: float = CombatTuning.FIGHTER_SCALE
const PALETTE_MATERIAL = preload("res://fighter/dust_palette.tres")
static var manifest: Dictionary = {}
static var loaded: bool = false
static var textures: Dictionary = {}
var death_clock: float = 0.0

static func available() -> bool:
	if not loaded:
		loaded = true
		if FileAccess.file_exists(ROOT + "manifest.json"):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "manifest.json"))
			if parsed is Dictionary:
				manifest = parsed
				manifest["sprites"].merge(DeathAnimation.load_data().get("sprites",{}))
	return manifest.has("sprites") and ResourceLoader.exists(ROOT + "spr_pmid.png") and FileAccess.file_exists(SwordMotion.PATH)

static func texture(name: String) -> Texture2D:
	if name.begins_with("body_death_") and name != "body_death_impact": name = name.trim_prefix("body_")
	elif name.begins_with("blade_death_") and name != "blade_death_impact": name = name.trim_prefix("blade_")
	if not textures.has(name):
		var path: String = ROOT + name + ".png"
		textures[name] = load(path) if ResourceLoader.exists(path) else null
	return textures[name] as Texture2D

static func frame_rect(name: String,index: int,width: int,height: int) -> Rect2:
	var columns: int = int(manifest.get("sprites",{}).get(name,{}).get("columns",0))
	return Rect2((index%columns)*width,(index/columns)*height,width,height) if columns > 0 else Rect2(index*width,0,width,height)

func refresh(sprite: Sprite2D, sword_sprite: Sprite2D, combat: CombatState, velocity: Vector2, delta: float, tint: Color) -> void:
	var pose: Dictionary = SwordMotion.sample(combat,velocity.x)
	death_clock = death_clock+delta if combat.health <= 0 else 0.0
	if combat.health <= 0: pose["frame"] = mini(13,int(death_clock*18))
	var animation: String = pose["animation"]
	var image: Texture2D = texture(animation)
	if image == null or not manifest["sprites"].has(animation): return
	var info: Dictionary = manifest["sprites"][animation]
	var count: int = int(info["frames"])
	sprite.texture = image
	sprite.hframes = count
	sprite.vframes = 1
	sprite.frame = clampi(pose["frame"],0,count-1)
	sprite.position = Vector2.ZERO
	sprite.offset = Vector2(float(info["size"][0])/2-float(info["origin"][0]),float(info["size"][1])/2-float(info["origin"][1])-25)
	sprite.scale = Vector2(SCALE*combat.facing,SCALE)
	sprite.rotation = 0
	sprite.modulate = tint
	sprite.material = PALETTE_MATERIAL
	if combat.phase.begins_with("gun"):
		GunArt.show_frame(sprite,GunMotion.sample(combat)["key"],combat,tint)
	var slash_name: String = {"spr_phigh":"spr_highs","spr_pmid":"spr_mids","spr_plow":"spr_lows"}[SwordMotion.source_family(combat.slash_angle)]
	sword_sprite.visible = (combat.phase == "knife_active" or pose.get("show_slash",false)) and combat.health > 0
	if not sword_sprite.visible: return
	var slash: Dictionary = manifest["sprites"].get(slash_name,{})
	if slash.is_empty(): sword_sprite.hide(); return
	sword_sprite.texture = texture(slash_name)
	sword_sprite.hframes = int(slash["frames"])
	sword_sprite.vframes = 1
	sword_sprite.frame = int(pose["slash_frame"])
	sword_sprite.position = Vector2.ZERO
	sword_sprite.offset = Vector2(float(slash["size"][0])/2-float(slash["origin"][0]),float(slash["size"][1])/2-float(slash["origin"][1])-25)
	sword_sprite.scale = Vector2(SCALE*combat.facing,SCALE)
	sword_sprite.rotation = 0
	sword_sprite.modulate = Color.WHITE
