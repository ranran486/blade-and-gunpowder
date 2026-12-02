class_name DeathView
extends Node2D

var appearance_id: String = "current"
var spec: Dictionary = {}
var pieces: Array[Dictionary] = []
var clock: float = 0.0
var tint: Color = Color.WHITE

func _ready() -> void:
	material = ReferenceArt.PALETTE_MATERIAL

func reset() -> void:
	spec = {}
	pieces.clear()
	clock = 0
	hide()
	queue_redraw()

func configure(data: Dictionary, color: Color,look: String = "current") -> void:
	if spec == data and appearance_id == look: return
	appearance_id = look
	reset()
	spec = data.duplicate(true)
	tint = color
	if spec.is_empty() or not ReferenceArt.available(): return
	if spec["mode"] == "split": build_split()
	show()

func build_split() -> void:
	var name: String = spec["pose_animation"]
	var info: Dictionary = ReferenceArt.manifest["sprites"][name]
	var width: int = info["size"][0]
	var height: int = info["size"][1]
	var original: Image = ReferenceArt.texture(name).get_image().get_region(Rect2i(int(spec["pose_frame"])*width,0,width,height))
	var cosmetic: Image = original if appearance_id == "current" else WardrobeArt.raw_texture(name,appearance_id).get_image().get_region(Rect2i(int(spec["pose_frame"])*width,0,width,height))
	var origin := Vector2(info["origin"][0],info["origin"][1]+25)
	var body_rows: Array = SwordMotion.frame_profile(name,int(spec["pose_frame"]))["boxes"]
	var ownership: Dictionary = {}
	for y in height:
		for x in width:
			if original.get_pixel(x,y).a == 0: continue
			var local: Vector2 = (Vector2(x+0.5,y+0.5)-origin)*CombatTuning.FIGHTER_SCALE
			var body_pixel: bool = body_rows.is_empty()
			for row in body_rows:
				if Rect2(row).has_point(local): body_pixel = true; break
			ownership[Vector2i(x,y)] = (1 if CutDamage.detached(local,spec) else 0) if body_pixel else 2
	# Separate the sword from the corpse. A long attached blade must not act
	# as a prop that holds the fallen torso above the ground.
	for group in 3:
		var detached: bool = group > 0
		var image: Image = original.duplicate()
		var bounds := Rect2i()
		for y in height:
			for x in width:
				var pixel := Vector2(x+0.5,y+0.5)
				if image.get_pixel(x,y).a == 0: continue
				if ownership[Vector2i(x,y)] != group:
					image.set_pixel(x,y,Color.TRANSPARENT)
				else:
					if group < 2 and cosmetic.get_pixel(x,y).a > 0: image.set_pixel(x,y,cosmetic.get_pixel(x,y))
					bounds = Rect2i(x,y,1,1) if bounds.size == Vector2i.ZERO else bounds.merge(Rect2i(x,y,1,1))
					for offset in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
						var neighbor: Vector2i = Vector2i(x,y)+Vector2i(offset)
						if neighbor.x < 0 or neighbor.x >= width or neighbor.y < 0 or neighbor.y >= height: continue
						if group < 2 and ownership.has(neighbor) and int(ownership[neighbor]) < 2 and int(ownership[neighbor]) != group:
							image.set_pixel(x,y,Color("982a30"))
		if bounds.size == Vector2i.ZERO: continue
		var pivot: Vector2 = (Vector2(bounds.get_center())-origin)*CombatTuning.FIGHTER_SCALE
		pivot.x *= int(spec["facing"])
		var strength: float = lerpf(0.7,1.0,float(spec["depth"]))
		var crop: Image = image.get_region(bounds)
		var corners := PackedVector2Array()
		for y in crop.get_height():
			for x in crop.get_width():
				if crop.get_pixel(x,y).a == 0: continue
				for offset in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
					corners.append((Vector2(x,y)+Vector2(offset)-Vector2(bounds.size)*0.5)*CombatTuning.FIGHTER_SCALE)
		var draw_rect := Rect2(-Vector2(bounds.size)*CombatTuning.FIGHTER_SCALE*0.5,Vector2(bounds.size)*CombatTuning.FIGHTER_SCALE)
		if appearance_id != "current" and group < 2:
			var visual := Image.create_empty(width,height,false,Image.FORMAT_RGBA8)
			var visual_bounds := Rect2i()
			var body_points: Array = []
			for point in ownership:
				if ownership[point] < 2: body_points.append(point)
			for y in height:
				for x in width:
					if cosmetic.get_pixel(x,y).a == 0: continue
					var point := Vector2i(x,y)
					var owner: int = int(ownership.get(point,-1))
					if owner < 0:
						var distance: float = INF
						for candidate in body_points:
							var squared: float = Vector2(point).distance_squared_to(Vector2(candidate))
							if squared < distance: distance = squared; owner = int(ownership[candidate])
					if owner != group: continue
					visual.set_pixel(x,y,cosmetic.get_pixel(x,y))
					visual_bounds = Rect2i(x,y,1,1) if visual_bounds.size == Vector2i.ZERO else visual_bounds.merge(Rect2i(x,y,1,1))
			if visual_bounds.size != Vector2i.ZERO:
				crop = visual.get_region(visual_bounds)
				draw_rect = Rect2((Vector2(visual_bounds.position)-Vector2(bounds.get_center()))*CombatTuning.FIGHTER_SCALE,Vector2(visual_bounds.size)*CombatTuning.FIGHTER_SCALE)
		pieces.append({"texture":ImageTexture.create_from_image(crop),"draw_rect":draw_rect,"role":"weapon" if group == 2 else ("severed" if detached else "body"),"vertices":Geometry2D.convex_hull(corners),"size":Vector2(bounds.size)*CombatTuning.FIGHTER_SCALE,"position":pivot,"initial":pivot,"rotation":0.0,"velocity":Vector2(int(spec["direction"])*(65 if detached else 16),-95 if detached else -18)*strength,"spin":float(spec["direction"])*(3.0 if detached else 1.2),"rest_angle":float(spec["direction"])*PI/2,"grounded":false,"resting":false})

func advance(delta: float) -> void:
	if spec.is_empty(): return
	clock += delta
	for piece in pieces:
		if piece["resting"]: continue
		if piece["grounded"]:
			piece["rotation"] = move_toward(float(piece["rotation"]),float(piece["rest_angle"]),5.0*delta)
			piece["velocity"].x = move_toward(float(piece["velocity"].x),0.0,180*delta)
			piece["position"].x += float(piece["velocity"].x)*delta
		else:
			piece["velocity"] += Vector2(0,420)*delta
			piece["position"] += piece["velocity"]*delta
			piece["rotation"] += float(piece["spin"])*delta
		var support: float = -INF
		for vertex in piece["vertices"]:
			var mirrored := Vector2(vertex.x*int(spec["facing"]),vertex.y)
			support = maxf(support,mirrored.rotated(piece["rotation"]).y)
		if piece["grounded"] or Vector2(piece["position"]).y+support >= 0 and Vector2(piece["velocity"]).y >= 0:
			piece["position"].y = -support
			piece["velocity"].y = 0.0
			piece["grounded"] = true
			piece["resting"] = is_equal_approx(piece["rotation"],piece["rest_angle"]) and is_zero_approx(piece["velocity"].x)
	queue_redraw()

func draw_native(name: String, drift: float = 0.0) -> void:
	if name.is_empty(): return
	var info: Dictionary = ReferenceArt.manifest["sprites"][name]
	var frame: int = mini(int(info["frames"])-1,int(clock*18))
	var size_value := Vector2(info["size"][0],info["size"][1])
	var origin := Vector2(info["origin"][0],info["origin"][1]+25)
	var position: Vector2 = -origin*CombatTuning.FIGHTER_SCALE
	if int(spec["facing"]) < 0: position.x = (origin.x-size_value.x)*CombatTuning.FIGHTER_SCALE
	position.x += drift
	draw_texture_rect_region(WardrobeArt.raw_texture(name,appearance_id),Rect2(position,Vector2(size_value.x*CombatTuning.FIGHTER_SCALE*int(spec["facing"]),size_value.y*CombatTuning.FIGHTER_SCALE)) if int(spec["facing"]) > 0 else Rect2(Vector2(position.x+size_value.x*CombatTuning.FIGHTER_SCALE,position.y),Vector2(-size_value.x*CombatTuning.FIGHTER_SCALE,size_value.y*CombatTuning.FIGHTER_SCALE)),Rect2(frame*size_value.x,0,size_value.x,size_value.y),tint)

func _draw() -> void:
	if spec.is_empty(): return
	if spec["mode"] == "native":
		draw_native(spec["animation"])
		draw_native(spec["companion"],float(spec["direction"])*minf(clock,0.45)*(72 if spec["part"] == "head" else 24))
	else:
		for piece in pieces:
			draw_set_transform(Vector2(piece["position"]).round(),piece["rotation"],Vector2(int(spec["facing"]),1))
			draw_texture_rect(piece["texture"],piece.get("draw_rect",Rect2(-Vector2(piece["size"])*0.5,piece["size"])),false,tint)
		draw_set_transform(Vector2.ZERO)
