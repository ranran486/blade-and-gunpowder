class_name CorpseBody
extends RefCounted

# Authoritative, finite pixel volumes. Masks retain original source pixels;
# clients receive compact masks/transforms, never client-generated sever events.
const MAX_PARTS: int = 16
const DEATH_FPS: float = 6.0 # Reference-paced collapse; source timing is not fully recovered.
var animation: String = ""
var frame: int = 0
var facing: int = 1
var serial: int = 0
var parts: Array[Dictionary] = []
var cache: Dictionary = {}
var hulls: Dictionary = {}
var width: int = 0
var height: int = 0
var origin := Vector2.ZERO
var impact_changed: bool = false
var age: float = 0.0
var death_phase: String = "impact"
var wound: Dictionary = {}
var redirects: Dictionary = {}
var spatial: Dictionary = {}
static var profile_enabled: bool = false
var contact_usec: int = 0
var strike_usec: int = 0
var study_clip: String = ""

func prepare() -> void:
	var geometry: Dictionary = CorpseGeometry.get_frame(animation,frame)
	if geometry.is_empty(): return
	width = geometry["width"]; height = geometry["height"]; origin = geometry["origin"]

func part_width(part: Dictionary) -> int:
	return int(part.get("width",width))

func part_height(part: Dictionary) -> int:
	return int(part.get("height",height))

func invalidate(id: int) -> void:
	cache.erase(id); hulls.erase(id); spatial.erase(id)

func cached_part(name: String,index: int,role: String) -> Dictionary:
	var geometry: Dictionary = CorpseGeometry.get_frame(name,index)
	if geometry.is_empty() or geometry[role].is_empty(): return {}
	serial += 1
	var volume: Dictionary = geometry[role]
	var pivot: Vector2 = volume["pivot"]
	var offset: Vector2 = (pivot-Vector2(geometry["origin"]))*CombatTuning.FIGHTER_SCALE
	var part := {"id":serial,"animation":name,"frame":index,"width":geometry["width"],"height":geometry["height"],"mask":volume["mask"],"pivot":pivot,"position":offset*Vector2(facing,1),"rotation":0.0,"velocity":Vector2.ZERO,"spin":0.0,"mass":volume["mass"],"inertia":volume["inertia"],"axis":volume["axis"],"rest_angle":PI/2,"grounded":false,"resting":false,"role":role,"last_action":-1,"impulse_action":-1,"whole":true,"collapse_animation":""}
	cache[serial] = volume["pixels"]
	var polygon := PackedVector2Array()
	for vertex in volume["hull"]: polygon.append(Vector2(vertex)*Vector2(facing,1))
	hulls[serial] = polygon
	return part

func create(spec: Dictionary) -> void:
	parts.clear(); cache.clear(); hulls.clear(); spatial.clear(); redirects.clear(); serial = 0; age = 0.0; death_phase = "impact"
	study_clip = String(spec.get("clip",""))
	if not ReferenceArt.available(): animation = ""; return
	animation = spec["pose_animation"]; frame = int(spec["pose_frame"]); facing = int(spec["facing"])
	prepare()
	var study: Dictionary = DeathAnimation.clip(study_clip)
	if not study.is_empty() and spec["mode"] == "native":
		create_study(study,spec)
		return
	var geometry: Dictionary = CorpseGeometry.get_frame(animation,frame)
	if geometry.is_empty(): return
	var groups: Array[PackedInt32Array] = [PackedInt32Array(),PackedInt32Array(),PackedInt32Array()]
	var native: bool = spec["mode"] == "native" and not CorpseGeometry.get_frame(spec["animation"],0).is_empty()
	if not geometry["body"].is_empty():
		for pixel in geometry["body"]["pixels"]:
			var local: Vector2 = (Vector2(pixel%width+0.5,floori(float(pixel)/width)+0.5)-origin)*CombatTuning.FIGHTER_SCALE
			groups[1 if float(spec["depth"]) >= 0.55 and CutDamage.detached(local,spec) else 0].append(pixel)
	if not geometry["weapon"].is_empty(): groups[2] = geometry["weapon"]["pixels"]
	for group in 3:
		if groups[group].is_empty(): continue
		var piece: Dictionary
		if group == 0 and native:
			piece = cached_part(spec["animation"],0,"body")
			piece["collapse_animation"] = spec["animation"]
			piece["collapse_offset"] = Vector2.ZERO
			var support: float = -INF
			for vertex in hull(piece): support = maxf(support,Vector2(vertex).y)
			piece["collapse_offset"].y = -support-Vector2(piece["position"]).y
			piece["position"] += piece["collapse_offset"]
		elif group == 2:
			piece = cached_part(animation,frame,"weapon")
		else:
			piece = make_part(groups[group],"body")
			if group == 1 and native and not String(spec["companion"]).is_empty():
				var initial: Vector2 = piece["position"]
				invalidate(int(piece["id"]))
				piece = cached_part(spec["companion"],0,"body")
				piece["position"] = initial
			piece["seam"] = true
		if group == 0 and not native and not CorpseGeometry.get_frame(spec["animation"],0).is_empty():
			# Keep the exact struck pixels on impact, then carry the surviving
			# volume through the complete source collapse with a persistent cut.
			piece["collapse_animation"] = spec["animation"]
			var full_bounds: Rect2 = geometry["body"]["bounds"]
			var cut: Vector2 = Vector2(spec["point"])/CombatTuning.FIGHTER_SCALE+origin
			piece["collapse_cut"] = {"part":spec["part"],"uv":(cut-full_bounds.position)/full_bounds.size,"vertical":CombatTuning.cut_family(float(spec["slash"])) != 1}
			var source_head: Rect2 = geometry["body"]["head"]
			var head_total: int = 0; var head_kept: int = 0
			for pixel in geometry["body"]["pixels"]:
				if not source_head.has_point(Vector2(pixel%width+0.5,pixel/width+0.5)): continue
				head_total += 1
				if groups[0].has(pixel): head_kept += 1
			piece["collapse_cut"]["keep_head"] = head_kept*2 >= head_total
			piece["collapse_offset"] = Vector2.ZERO
		# The supporting remnant does not receive a launch impulse. A severed
		# lower leg stays planted; upper body/head/arm and the sword can fall.
		if group == 0 or group == 1 and spec["part"] == "leg":
			piece["ground_anchor"] = true
		var inverse_mass: float = clampf(1.0/float(piece["mass"]),0.35,2.5)
		piece["velocity"] = Vector2(int(spec["direction"])*(38 if group else 12),-65 if group else -8)*inverse_mass
		piece["spin"] = float(spec["direction"])*(1.8 if group else 0.8)*sqrt(inverse_mass)
		piece["rest_angle"] = stable_angle(piece,float(spec["direction"])*PI/2)
		if piece.get("ground_anchor",false):
			piece["velocity"] = Vector2.ZERO; piece["spin"] = 0.0
			if group == 1: piece["grounded"] = true; piece["resting"] = true; piece["rest_angle"] = 0.0
		parts.append(piece)
	wound = attachment(Vector2(spec["point"])*Vector2(facing,1))
	wound["normal"] = Vector2(0,-1) if spec["part"] == "head" else Vector2.from_angle(float(spec["slash"])+PI/2)*Vector2(int(spec["direction"]),1)
	mark_wound()
	if not study.is_empty():
		# Arbitrary deep cuts retain the struck-pixel partition and persistent
		# removed region; only the surviving collapse and equipment are enriched.
		for part in parts:
			if String(part.get("collapse_animation","")).is_empty(): continue
			for layer in study["layers"]:
				if layer["track"] == "body": set_study_track(part,layer,study)
		for layer in study["layers"]:
			if layer["track"] == "gun":
				add_study_part(layer,study)
				var gun: Dictionary = parts.back()
				var grip: Vector2 = spec.get("gun_grip",Vector2(10*facing,-23)*CombatTuning.FIGHTER_SCALE)
				var initial: Array = study["initial_grip"]
				gun["position"] += grip-Vector2(float(initial[0])*facing,float(initial[1]))*CombatTuning.FIGHTER_SCALE
				gun["study_impact_offset"] = true
				if spec["part"] == "arm": bind_severed_gun(gun,grip)

func bind_severed_gun(gun: Dictionary,hand: Vector2) -> void:
	for part in parts:
		if part["role"] != "body" or not part.get("seam",false) or not String(part["collapse_animation"]).is_empty(): continue
		var nearest: Vector2 = part["position"]
		var distance: float = INF
		for pixel in pixels(part):
			var p: Vector2 = point(pixel,part)
			if p.distance_squared_to(hand) < distance: nearest = p; distance = p.distance_squared_to(hand)
		gun["gear_binding"] = {"id":part["id"],"local":(nearest-Vector2(part["position"])).rotated(-float(part["rotation"]))}
		gun["gear_offset"] = Vector2(3*facing,0)*CombatTuning.FIGHTER_SCALE
		gun["collapse_animation"] = ""
		gun["position"] = nearest+Vector2(gun["gear_offset"]).rotated(part["rotation"])
		gun["rotation"] = part["rotation"]
		return

func set_study_track(part: Dictionary,layer: Dictionary,study: Dictionary) -> void:
	part["collapse_animation"] = layer["name"]
	part["study_timeline"] = layer["timeline"]
	part["study_fps"] = study["fps"]
	part["study_track"] = layer["track"]

func add_study_part(layer: Dictionary,study: Dictionary) -> void:
	var part: Dictionary = cached_part(layer["name"],int(layer["timeline"][0]),layer["role"])
	if part.is_empty(): return
	set_study_track(part,layer,study)
	part["ground_anchor"] = layer["track"] == "body"
	part["rest_angle"] = 0.0
	if part["ground_anchor"]:
		var support: float = -INF
		for vertex in hull(part): support = maxf(support,Vector2(vertex).y)
		part["position"].y = -support
	parts.append(part)

func create_study(study: Dictionary,spec: Dictionary) -> void:
	for layer in study["layers"]: add_study_part(layer,study)
	wound = attachment(Vector2(spec["point"])*Vector2(facing,1))
	wound["normal"] = spec.get("impact_direction",Vector2(int(spec["direction"]),-0.3))
	mark_wound()

func advance_study(part: Dictionary,delta: float) -> void:
	var name: String = part["collapse_animation"]
	var timeline: Array = part["study_timeline"]
	var tick: int = mini(timeline.size()-1,int(age*float(part["study_fps"])))
	var index: int = int(timeline[tick])
	if index != int(part["frame"]) or part["animation"] != name or part.has("study_impact_offset"):
		part.erase("study_impact_offset")
		var next: Dictionary = CorpseGeometry.get_frame(name,index)
		var volume: Dictionary = collapse_volume(part,name,index) if part.has("collapse_cut") else next[part["role"]]
		var old: Vector2 = part["position"]
		part["animation"] = name; part["width"] = next["width"]; part["height"] = next["height"]
		part["frame"] = index; part["mask"] = volume["mask"]; part["pivot"] = volume["pivot"]
		part["mass"] = volume["mass"]; part["inertia"] = volume["inertia"]; part["axis"] = volume["axis"]
		part["whole"] = not part.has("collapse_cut")
		part["position"] = (Vector2(volume["pivot"])-Vector2(next["origin"]))*CombatTuning.FIGHTER_SCALE*Vector2(facing,1)
		part["velocity"] = (Vector2(part["position"])-old)/maxf(delta,age-float(part.get("pose_time",0)))
		part["pose_time"] = age
		invalidate(int(part["id"])); cache[part["id"]] = volume["pixels"]
		if part.get("ground_anchor",false):
			var support: float = -INF
			for vertex in hull(part): support = maxf(support,Vector2(vertex).y)
			part["position"].y = -support
	if age >= float(timeline.size()-1)/float(part["study_fps"]):
		part["collapse_animation"] = ""; part["velocity"] = Vector2.ZERO
		part["grounded"] = true; part["resting"] = true

func pixel_volume(pixels: PackedInt32Array,w: int,h: int) -> Dictionary:
	var mask := PackedByteArray()
	mask.resize(ceili(float(w*h)/8))
	var center := Vector2.ZERO
	var xx: float = 0.0; var yy: float = 0.0; var xy: float = 0.0
	for pixel in pixels:
		mask[pixel>>3] |= 1 << (pixel & 7)
		var p := Vector2(pixel%w+0.5,floori(float(pixel)/w)+0.5)
		center += p; xx += p.x*p.x; yy += p.y*p.y; xy += p.x*p.y
	center /= pixels.size()
	var mass: float = maxf(0.12,float(pixels.size())/260.0)
	xx -= pixels.size()*center.x*center.x; yy -= pixels.size()*center.y*center.y; xy -= pixels.size()*center.x*center.y
	var inertia: float = (xx+yy)*CombatTuning.FIGHTER_SCALE*CombatTuning.FIGHTER_SCALE*mass/pixels.size()
	return {"mask":mask.compress(FileAccess.COMPRESSION_DEFLATE),"pivot":center,"mass":mass,"inertia":maxf(4.0,inertia),"axis":-atan2(2*xy,xx-yy)*0.5}

func make_part(pixels: PackedInt32Array, role: String, parent: Dictionary = {}) -> Dictionary:
	var w: int = part_width(parent); var h: int = part_height(parent)
	var volume: Dictionary = pixel_volume(pixels,w,h)
	var pivot: Vector2 = (Vector2(volume["pivot"])-origin)*CombatTuning.FIGHTER_SCALE
	serial += 1; cache[serial] = pixels
	var part := {"id":serial,"animation":parent.get("animation",animation),"frame":parent.get("frame",frame),"width":w,"height":h,"position":Vector2(pivot.x*facing,pivot.y),"rotation":0.0,"velocity":Vector2.ZERO,"spin":0.0,"rest_angle":PI/2,"grounded":false,"resting":false,"role":role,"last_action":-1,"impulse_action":-1,"whole":false,"collapse_animation":"","seam":true}
	part.merge(volume)
	return part

func stable_angle(part: Dictionary, near_angle: float) -> float:
	# Principal occupied-pixel axis gives a flat resting orientation. Transparent
	# source margins and the sword cannot change a limb's centre of mass.
	var angle: float = float(part.get("axis",0))*facing
	return near_angle+angle_difference(near_angle,angle) if absf(angle_difference(near_angle,angle)) <= PI/2 else near_angle+angle_difference(near_angle,angle+PI)

func pixels(part: Dictionary) -> PackedInt32Array:
	var id: int = part["id"]
	if cache.has(id): return cache[id]
	if part.get("whole",false):
		var geometry: Dictionary = CorpseGeometry.get_frame(part["animation"],part["frame"])
		if not geometry.is_empty() and not geometry[part["role"]].is_empty():
			cache[id] = geometry[part["role"]]["pixels"]; return cache[id]
	var count: int = part_width(part)*part_height(part)
	var mask: PackedByteArray = PackedByteArray(part["mask"]).decompress(ceili(float(count)/8),FileAccess.COMPRESSION_DEFLATE)
	var result := PackedInt32Array()
	for pixel in count:
		if mask[pixel>>3] & (1 << (pixel & 7)): result.append(pixel)
	cache[id] = result
	return result

func local_pixel(pixel: int, part: Dictionary) -> Vector2:
	var w: int = part_width(part)
	return (Vector2(pixel%w+0.5,floori(float(pixel)/w)+0.5)-Vector2(part["pivot"]))*CombatTuning.FIGHTER_SCALE*Vector2(facing,1)

func hull(part: Dictionary) -> PackedVector2Array:
	var id: int = part["id"]
	if not hulls.has(id) and part.get("whole",false):
		var geometry: Dictionary = CorpseGeometry.get_frame(part["animation"],part["frame"])
		if not geometry.is_empty() and not geometry[part["role"]].is_empty():
			var polygon := PackedVector2Array()
			for p in geometry[part["role"]]["hull"]: polygon.append(Vector2(p)*Vector2(facing,1))
			hulls[id] = polygon
	if not hulls.has(id):
		var corners := PackedVector2Array()
		# Four corners of each row's extremes give exactly the same convex hull
		# as four corners of every pixel, including holes/disconnected islands.
		var rows: Dictionary = {}
		var w: int = part_width(part)
		for pixel in pixels(part):
			var y: int = pixel/w; var x: int = pixel%w
			if not rows.has(y): rows[y] = Vector2i(x,x)
			else: rows[y] = Vector2i(mini(rows[y].x,x),maxi(rows[y].y,x))
		for y in rows:
			for x in [rows[y].x,rows[y].y]:
				var center: Vector2 = local_pixel(y*w+x,part)
				for offset in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]: corners.append(center+Vector2(offset)*CombatTuning.FIGHTER_SCALE*0.5)
		hulls[id] = Geometry2D.convex_hull(corners)
	return hulls[id]

func point(pixel: int, part: Dictionary) -> Vector2:
	return Vector2(part["position"])+local_pixel(pixel,part).rotated(part["rotation"])

func advance(delta: float) -> void:
	age += delta
	death_phase = "collapse" if age >= 1.0/60 else "impact"
	var collapsing: bool = false
	for part in parts:
		if part.has("gear_binding"): continue
		if not String(part.get("collapse_animation","")).is_empty():
			collapsing = true
			advance_collapse(part,delta)
			continue
		if part.get("ground_anchor",false):
			part["velocity"] = Vector2.ZERO; part["spin"] = 0.0
			part["rotation"] = 0.0
			var support: float = -INF
			for p in hull(part): support = maxf(support,Vector2(p).y)
			part["position"].y = -support
			part["grounded"] = true; part["resting"] = true
			continue
		if part["resting"]: continue
		if part["grounded"]:
			var difference: float = angle_difference(float(part["rotation"]),float(part["rest_angle"]))
			var weight: float = clampf(float(part["inertia"])/250,0.7,2.5)
			part["spin"] = move_toward(float(part["spin"]),difference*7/weight,14*delta)
			var turn: float = float(part["spin"])*delta
			if absf(turn) >= absf(difference) or absf(difference) < 0.012:
				part["rotation"] = float(part["rest_angle"]); part["spin"] = 0.0
			else: part["rotation"] += turn
			part["velocity"].x = move_toward(float(part["velocity"].x),0,260*delta)
		else:
			part["velocity"] += Vector2(0,700)*delta
			part["rotation"] += float(part["spin"])*delta
		part["position"] += part["velocity"]*delta
		var support: float = -INF
		# Every occupied pixel contributes its four corners; transparent margins
		# and the dropped sword cannot hold the body above the floor.
		for vertex in hull(part): support = maxf(support,Vector2(vertex).rotated(part["rotation"]).y)
		if part["grounded"] or Vector2(part["position"]).y+support >= 0 and Vector2(part["velocity"]).y >= 0:
			part["position"].y = -support
			if not part["grounded"]:
				part["velocity"].x *= 0.60
				part["spin"] *= 0.55
				part["rest_angle"] = stable_angle(part,float(part["rotation"])+signf(float(part["spin"]))*0.3)
			part["velocity"].y = 0.0
			part["grounded"] = true
			part["resting"] = is_equal_approx(part["rotation"],part["rest_angle"]) and is_zero_approx(part["velocity"].x)
	for part in parts:
		if not part.has("gear_binding"): continue
		var binding: Dictionary = resolve_attachment(part["gear_binding"])
		if binding.is_empty(): part.erase("gear_binding"); continue
		part["gear_binding"] = binding["attachment"]
		part["rotation"] = binding["rotation"]
		part["position"] = Vector2(binding["position"])+Vector2(part["gear_offset"]).rotated(part["rotation"])
		for parent in parts:
			if parent["id"] == part["gear_binding"]["id"]:
				part["grounded"] = parent["grounded"]; part["resting"] = parent["resting"]
				if parent["grounded"]:
					var bottom: float = 0.0
					for vertex in hull(part): bottom = maxf(bottom,Vector2(part["position"]).y+Vector2(vertex).rotated(part["rotation"]).y)
					parent["position"].y -= bottom; part["position"].y -= bottom
	if not collapsing: death_phase = "settled"

func collapse_volume(part: Dictionary,name: String,index: int) -> Dictionary:
	var next: Dictionary = CorpseGeometry.get_frame(name,index)
	if not part.has("collapse_cut"): return next["body"]
	var cut: Dictionary = part["collapse_cut"]
	var bounds: Rect2 = next["body"]["bounds"]
	var head: Rect2 = next["body"]["head"]
	var kept := PackedInt32Array()
	for pixel in next["body"]["pixels"]:
		var point := Vector2(pixel%int(next["width"])+0.5,pixel/int(next["width"])+0.5)
		var uv: Vector2 = (point-bounds.position)/bounds.size
		var removed: bool
		if cut["part"] == "arm":
			# Carry either side of the cut through the pose, protecting the head.
			# Back-side cuts must not restore their missing pixels on frame change.
			removed = (uv.x >= maxf(0.72,float(cut["uv"].x)) if cut["uv"].x >= 0.5 else uv.x <= minf(0.28,float(cut["uv"].x))) and not head.has_point(point)
		elif cut["part"] == "leg": removed = uv.y >= float(cut["uv"].y)
		elif cut["vertical"]: removed = uv.x >= float(cut["uv"].x) if cut["uv"].x >= 0.5 else uv.x <= float(cut["uv"].x)
		else: removed = uv.y <= float(cut["uv"].y)
		# Head ownership is anatomical: a bending head cannot cross a fixed
		# screen-space cut and disappear, or reappear on a severed lower body.
		if head.has_point(point): removed = not cut["keep_head"]
		if not removed: kept.append(pixel)
	if kept.is_empty(): kept.append(next["body"]["pixels"][-1])
	var fragment: Dictionary = pixel_volume(kept,next["width"],next["height"])
	fragment["pixels"] = kept
	return fragment

func advance_collapse(part: Dictionary,delta: float) -> void:
	if part.has("study_timeline"):
		advance_study(part,delta)
		return
	var name: String = part["collapse_animation"]
	var count: int = ReferenceArt.manifest["sprites"][name]["frames"]
	var index: int = mini(count-1,int(maxf(0,age-1.0/60)*DEATH_FPS))
	if index != int(part["frame"]) or part["animation"] != name:
		var old_position: Vector2 = part["position"]
		var next: Dictionary = CorpseGeometry.get_frame(name,index)
		var volume: Dictionary = collapse_volume(part,name,index)
		part["animation"] = name; part["width"] = next["width"]; part["height"] = next["height"]
		part["whole"] = not part.has("collapse_cut")
		part["frame"] = index; part["mask"] = volume["mask"]; part["pivot"] = volume["pivot"]
		part["mass"] = volume["mass"]; part["inertia"] = volume["inertia"]; part["axis"] = volume["axis"]
		part["position"] = (Vector2(volume["pivot"])-Vector2(next["origin"]))*CombatTuning.FIGHTER_SCALE*Vector2(facing,1)+Vector2(part["collapse_offset"])
		if part.get("ground_anchor",false):
			part["rotation"] = 0.0
		part["velocity"] = (Vector2(part["position"])-old_position)/maxf(delta,age-float(part.get("pose_time",0)))
		part["pose_time"] = age
		invalidate(int(part["id"]))
		cache[part["id"]] = volume["pixels"]
		var polygon := PackedVector2Array()
		if volume.has("hull"):
			for p in volume["hull"]: polygon.append(Vector2(p)*Vector2(facing,1))
			hulls[part["id"]] = polygon
		# Every source frame is planted independently. Different sheet margins
		# must never lift the lower body or pull it below the floor.
		var support: float = -INF
		for p in hull(part): support = maxf(support,Vector2(p).y)
		part["position"].y = -support
		part["velocity"] = Vector2.ZERO; part["spin"] = 0.0
	if age >= float(count)/DEATH_FPS+1.0/60:
		part["collapse_animation"] = ""; part["velocity"] = Vector2.ZERO
		part["grounded"] = true; part["resting"] = true; part["rest_angle"] = 0.0
		var support: float = -INF
		for p in hull(part): support = maxf(support,Vector2(p).y)
		part["position"].y = -support

func contact(a0: Vector2,a1: Vector2,previous: Dictionary,current: Dictionary,lower: float,upper: float,action: int) -> Dictionary:
	var started: int = Time.get_ticks_usec() if profile_enabled else 0
	var result: Dictionary = find_contact(a0,a1,previous,current,lower,upper,action)
	if profile_enabled: contact_usec = Time.get_ticks_usec()-started
	return result

func find_contact(a0: Vector2,a1: Vector2,previous: Dictionary,current: Dictionary,lower: float,upper: float,action: int) -> Dictionary:
	var steps: int = maxi(1,ceili(SwordGeometry.blade_travel(a0,a1,previous,current)/CombatTuning.SWORD_SWEEP_STEP))
	var first_touch: Dictionary = {}
	for index in maxi(1,ceili(steps*(upper-lower)))+1:
		var time: float = lerpf(lower,upper,float(index)/maxi(1,ceili(steps*(upper-lower))))
		var blade: Dictionary = SwordGeometry.at(previous,current,time)
		var ends: Array[Vector2] = SwordGeometry.points(a0.lerp(a1,time),blade)
		for part in parts:
			if part["role"] == "weapon" or int(part["last_action"]) == action: continue
			var possible_sever: bool = false
			if not first_touch.is_empty():
				possible_sever = fast_partition(part,ends[0],ends[1])
				if not possible_sever: continue
			var inverse_a: Vector2 = (ends[0]-Vector2(part["position"])).rotated(-float(part["rotation"]))
			var inverse_b: Vector2 = (ends[1]-Vector2(part["position"])).rotated(-float(part["rotation"]))
			var grid: Dictionary = pixel_grid(part)
			var radius: float = blade["radius"]
			var bounds := Rect2(inverse_a,Vector2.ZERO).expand(inverse_b).grow(radius+CombatTuning.FIGHTER_SCALE/2)
			if not bounds.intersects(grid["bounds"],true): continue
			var pivot: Vector2 = part["pivot"]
			var minimum: int = maxi(0,floori(bounds.position.y/CombatTuning.FIGHTER_SCALE+pivot.y-0.5))
			var maximum: int = mini(part_height(part)-1,ceili(bounds.end.y/CombatTuning.FIGHTER_SCALE+pivot.y-0.5))
			var touched: int = -1
			for row in range(minimum,maximum+1):
				for pixel in grid["rows"].get(row,PackedInt32Array()):
					var center: Vector2 = grid["points"][pixel]
					if bounds.has_point(center) and pixel_distance(inverse_a,inverse_b,center) <= radius:
						touched = pixel; break
				if touched >= 0: break
			if touched < 0: continue
			var hit := {"piece":int(part["id"]),"a":ends[0],"b":ends[1],"position":point(touched,part),"action":action}
			if first_touch.is_empty(): first_touch = hit
			# The predicate counts only, allocates no fragment arrays. Commit the
			# successful partition once, without losing later same-frame penetration.
			if possible_sever or fast_partition(part,ends[0],ends[1]):
				hit["split"] = split_pixels(part,ends[0],ends[1])
				if hit["split"]["sever"]: return hit
	return first_touch

func pixel_grid(part: Dictionary) -> Dictionary:
	var id: int = part["id"]
	if spatial.has(id): return spatial[id]
	var points: Dictionary = {}; var rows: Dictionary = {}; var bounds := Rect2()
	var w: int = part_width(part)
	for pixel in pixels(part):
		var p: Vector2 = local_pixel(pixel,part)
		points[pixel] = p
		bounds = Rect2(p,Vector2.ONE*0.001) if points.size() == 1 else bounds.expand(p)
		var row: int = pixel/w
		if not rows.has(row): rows[row] = PackedInt32Array()
		rows[row].append(pixel)
	for row in rows: rows[row].sort()
	spatial[id] = {"points":points,"rows":rows,"bounds":bounds.grow(CombatTuning.FIGHTER_SCALE/2)}
	return spatial[id]

static func pixel_distance(a: Vector2,b: Vector2,center: Vector2) -> float:
	var half: float = CombatTuning.FIGHTER_SCALE/2
	var left: Vector2 = center-Vector2.ONE*half
	var right: Vector2 = center+Vector2.ONE*half
	var direction: Vector2 = b-a
	var lower: float = 0.0; var upper: float = 1.0
	for dimension in 2:
		if absf(direction[dimension]) < 0.000001:
			if a[dimension] < left[dimension] or a[dimension] > right[dimension]: upper = -1
		else:
			var one: float = (left[dimension]-a[dimension])/direction[dimension]
			var two: float = (right[dimension]-a[dimension])/direction[dimension]
			lower = maxf(lower,minf(one,two)); upper = minf(upper,maxf(one,two))
	if lower <= upper: return 0.0
	var distance: float = minf(a.distance_squared_to(a.clamp(left,right)),b.distance_squared_to(b.clamp(left,right)))
	var length: float = direction.length_squared()
	for corner in [left,Vector2(right.x,left.y),right,Vector2(left.x,right.y)]:
		var nearest: Vector2 = a+direction*clampf((Vector2(corner)-a).dot(direction)/length,0,1) if length > 0.000001 else a
		distance = minf(distance,Vector2(corner).distance_squared_to(nearest))
	return sqrt(distance)

func split_pixels(part: Dictionary,a: Vector2,b: Vector2,collect: bool = true) -> Dictionary:
	if not collect: return {"sever":fast_partition(part,a,b)}
	var groups: Array[PackedInt32Array] = [PackedInt32Array(),PackedInt32Array()]
	var counts := Vector2i.ZERO
	var crossed: int = 0
	var near: int = 0
	var local_a: Vector2 = (a-Vector2(part["position"])).rotated(-float(part["rotation"]))
	var local_b: Vector2 = (b-Vector2(part["position"])).rotated(-float(part["rotation"]))
	var axis: Vector2 = (local_b-local_a).normalized()
	var length: float = local_a.distance_to(local_b)
	var points: Dictionary = pixel_grid(part)["points"]
	for pixel in pixels(part):
		var offset: Vector2 = Vector2(points[pixel])-local_a
		var side: int = 0 if axis.cross(offset) >= 0 else 1
		counts[side] += 1
		if collect: groups[side].append(pixel)
		var projection: float = offset.dot(axis)
		if absf(axis.cross(offset)) <= 3:
			near += 1
			if projection >= -2 and projection <= length+2: crossed += 1
	var sever: bool = parts.size() < MAX_PARTS and counts.x >= 6 and counts.y >= 6 and crossed >= 4 and near > 0 and float(crossed)/near >= 0.95
	return {"groups":groups,"sever":sever}

func fast_partition(part: Dictionary,a: Vector2,b: Vector2) -> bool:
	if parts.size() >= MAX_PARTS: return false
	var local_a: Vector2 = (a-Vector2(part["position"])).rotated(-float(part["rotation"]))
	var local_b: Vector2 = (b-Vector2(part["position"])).rotated(-float(part["rotation"]))
	var axis: Vector2 = (local_b-local_a).normalized()
	var length: float = local_a.distance_to(local_b)
	if length < 0.001: return false
	var grid: Dictionary = pixel_grid(part)
	var pivot: Vector2 = part["pivot"]
	var w: int = part_width(part)
	var near: int = 0; var crossed: int = 0
	var counts := Vector2i.ZERO
	# Binary search each sorted pixel row: count both half-planes without
	# visiting their pixels; visit only the three-pixel strip along the cut.
	for row in grid["rows"]:
		var row_pixels: PackedInt32Array = grid["rows"][row]
		var y: float = (row+0.5-pivot.y)*CombatTuning.FIGHTER_SCALE
		var cross_y: float = axis.x*(y-local_a.y)
		var start: int = 0; var end: int = row_pixels.size()
		if absf(axis.y) < 0.000001:
			counts[0 if cross_y >= 0 else 1] += row_pixels.size()
			if absf(cross_y) > 3: continue
		else:
			var boundary: float = (local_a.x+cross_y/axis.y)/(CombatTuning.FIGHTER_SCALE*facing)+pivot.x-0.5
			var left_group: int = 0 if axis.y*facing > 0 else 1
			var division: int = row_pixels.bsearch(row*w+floori(boundary),false) if left_group == 0 else row_pixels.bsearch(row*w+ceili(boundary))
			counts[left_group] += division; counts[1-left_group] += row_pixels.size()-division
			var margin: float = 3/absf(axis.y*CombatTuning.FIGHTER_SCALE)
			start = row_pixels.bsearch(row*w+ceili(boundary-margin-0.00001))
			end = row_pixels.bsearch(row*w+floori(boundary+margin+0.00001),false)
		for index in range(start,end):
			var offset: Vector2 = Vector2(grid["points"][row_pixels[index]])-local_a
			if absf(axis.cross(offset)) > 3: continue
			near += 1
			var projection: float = axis.dot(offset)
			if projection >= -2 and projection <= length+2: crossed += 1
	return counts.x >= 6 and counts.y >= 6 and crossed >= 4 and near > 0 and float(crossed)/near >= 0.95

func islands(group: PackedInt32Array,w: int = 0) -> Array[PackedInt32Array]:
	if w == 0: w = width
	var remaining: Dictionary = {}
	for pixel in group: remaining[pixel] = true
	var result: Array[PackedInt32Array] = []
	var small := PackedInt32Array()
	for first in group:
		if not remaining.has(first): continue
		var queue := PackedInt32Array([first])
		remaining.erase(queue[0])
		var cursor: int = 0
		while cursor < queue.size():
			var pixel: int = queue[cursor]
			cursor += 1
			for offset in [-1,1,-w,w]:
				if offset == -1 and pixel%w == 0 or offset == 1 and pixel%w == w-1: continue
				var next: int = pixel+offset
				if remaining.has(next): remaining.erase(next); queue.append(next)
		if queue.size() >= 6: result.append(queue)
		else: small.append_array(queue)
	if result.is_empty(): result.append(small)
	elif not small.is_empty():
		# Preserve every decorative source pixel without turning specks into
		# dozens of collision objects. Attach each to the nearest real island.
		for pixel in small:
			var closest: int = 0
			var distance: float = INF
			for index in result.size():
				for other in result[index]:
					var gap: float = Vector2(pixel%w,pixel/w).distance_squared_to(Vector2(other%w,other/w))
					if gap < distance: distance = gap; closest = index
			result[closest].append(pixel)
	return result

func strike(hit: Dictionary) -> bool:
	var started: int = Time.get_ticks_usec() if profile_enabled else 0
	var result: bool = commit_strike(hit)
	if profile_enabled: strike_usec = Time.get_ticks_usec()-started
	return result

func commit_strike(hit: Dictionary) -> bool:
	impact_changed = false
	for part in parts.duplicate():
		if int(part["id"]) != int(hit["piece"]): continue
		var a: Vector2 = hit["a"]
		var b: Vector2 = hit["b"]
		var split: Dictionary = hit.get("split",{})
		if split.is_empty(): split = split_pixels(part,a,b)
		var groups: Array = split["groups"]
		# A tip graze can move the piece, but cannot split a whole body at range.
		# Keep testing the same committed blade as it penetrates; apply impulse
		# only once, and never split across pixels beyond its finite reach.
		var sever: bool = split["sever"]
		var direction: float = signf(b.x-a.x)
		if is_zero_approx(direction): direction = 1
		if sever:
			impact_changed = true
			parts.erase(part)
			var children := PackedInt32Array()
			var foot: int = -1
			if part.get("ground_anchor",false):
				for pixel in pixels(part):
					if foot < 0 or pixel/part_width(part) > foot/part_width(part) or pixel/part_width(part) == foot/part_width(part) and absf(point(pixel,part).x) < absf(point(foot,part).x): foot = pixel
				if foot >= 0 and SwordGeometry.point_distance(point(foot,part),a,b) <= 4: foot = -1
			var fragments: Array[PackedInt32Array] = []
			for group in groups: fragments.append_array(islands(group,part_width(part)))
			if fragments.size()+parts.size() > MAX_PARTS: fragments.assign(groups)
			for group in fragments:
				var child: Dictionary = make_part(group,"body",part)
				var shift: Vector2 = (Vector2(child["pivot"])-Vector2(part["pivot"]))*CombatTuning.FIGHTER_SCALE*Vector2(facing,1)
				child["position"] = Vector2(part["position"])+shift.rotated(part["rotation"])
				child["rotation"] = part["rotation"]
				child["rest_angle"] = stable_angle(child,float(part["rotation"])+direction*0.5)
				var inverse_mass: float = clampf(1.0/float(child["mass"]),0.3,2.5)
				child["velocity"] = Vector2(part["velocity"])+Vector2(direction*(20 if group == groups[0] else 32),-42)*inverse_mass
				child["spin"] = float(part["spin"])+direction*(1.2 if group == groups[0] else -1.5)*sqrt(inverse_mass)
				child["last_action"] = hit["action"]
				if foot >= 0 and group.has(foot):
					child["ground_anchor"] = true
					child["velocity"] = Vector2.ZERO; child["spin"] = 0.0
					child["grounded"] = true; child["resting"] = true
				parts.append(child)
				children.append(int(child["id"]))
			redirects[part["id"]] = {"children":children,"pivot":part["pivot"],"bounds":pixel_grid(part)["bounds"],"native":not String(part.get("collapse_animation","")).is_empty()}
			invalidate(int(part["id"]))
		elif int(part["impulse_action"]) != int(hit["action"]):
			impact_changed = true
			part["impulse_action"] = int(hit["action"])
			if part.get("ground_anchor",false):
				# A tip graze must not cancel a death animation or kick its legs
				# into the air. Actual severing above releases only the cut child.
				wound = attachment(Vector2(hit.get("position",(a+b)*0.5)))
				mark_wound()
				return false
			part["collapse_animation"] = ""
			var impulse := Vector2(direction*25,-30)
			part["velocity"] += impulse*clampf(1.0/float(part["mass"]),0.3,2.5)
			var lever: Vector2 = Vector2(hit.get("position",(a+b)*0.5))-Vector2(part["position"])
			part["spin"] += clampf(lever.cross(impulse)/float(part["inertia"]),-3,3)
			part["grounded"] = false; part["resting"] = false
		wound = attachment(Vector2(hit.get("position",(a+b)*0.5)))
		wound["normal"] = Vector2(-(b-a).y,(b-a).x).normalized()
		if Vector2(wound["normal"]).y > 0: wound["normal"] *= -1
		for piece in parts:
			if piece["id"] == wound.get("id",-1): wound["normal"] = Vector2(wound["normal"]).rotated(-float(piece["rotation"])); break
		mark_wound()
		return sever
	return false

func mark_wound() -> void:
	for part in parts:
		if part["id"] != wound.get("id",-1): continue
		var at: Vector2 = Vector2(wound["local"])/CombatTuning.FIGHTER_SCALE*Vector2(facing,1)+Vector2(part["pivot"])
		part["wound_uv"] = at/Vector2(part_width(part),part_height(part))

func snapshot() -> Dictionary:
	return {} if animation.is_empty() else {"animation":animation,"frame":frame,"facing":facing,"serial":serial,"age":age,"death_phase":death_phase,"study_clip":study_clip,"redirects":redirects.duplicate(true),"parts":parts.duplicate(true)}

func apply_snapshot(data: Dictionary) -> void:
	if data.is_empty():
		animation = ""; study_clip = ""; parts.clear(); cache.clear(); hulls.clear(); spatial.clear(); redirects.clear(); return
	var changed: bool = animation != data["animation"] or frame != int(data["frame"]) or serial > int(data["serial"])
	animation = data["animation"]; frame = int(data["frame"]); facing = int(data["facing"]); serial = int(data["serial"]); age = float(data.get("age",0))
	death_phase = data.get("death_phase","settled"); redirects = data.get("redirects",{}).duplicate(true)
	study_clip = data.get("study_clip","")
	for part in parts:
		for incoming in data["parts"]:
			if int(part["id"]) == int(incoming["id"]) and (part["mask"] != incoming["mask"] or part.get("frame",frame) != incoming.get("frame",frame)): invalidate(int(part["id"]))
		if not data["parts"].any(func(p: Dictionary) -> bool: return p["id"] == part["id"]): invalidate(int(part["id"]))
	parts.assign(data["parts"].duplicate(true))
	if changed: cache.clear(); hulls.clear(); spatial.clear()
	prepare()

func attachment(position: Vector2) -> Dictionary:
	var best: float = INF
	var chosen: Dictionary = {}
	var closest := Vector2.ZERO
	var chosen_pixel: int = -1
	for part in parts:
		if part["role"] == "weapon": continue
		var local: Vector2 = (position-Vector2(part["position"])).rotated(-float(part["rotation"]))
		var grid: Dictionary = pixel_grid(part)
		var bounds: Rect2 = grid["bounds"]
		if local.distance_squared_to(local.clamp(bounds.position,bounds.end)) > best: continue
		var pivot: Vector2 = part["pivot"]
		var column: float = local.x/(CombatTuning.FIGHTER_SCALE*facing)+pivot.x-0.5
		var w: int = part_width(part)
		for row in grid["rows"]:
			var y: float = (row+0.5-pivot.y)*CombatTuning.FIGHTER_SCALE
			if (y-local.y)*(y-local.y) > best: continue
			var row_pixels: PackedInt32Array = grid["rows"][row]
			var at: int = row_pixels.bsearch(row*w+ceili(column))
			# Only the occupied columns directly left/right can be closest on
			# this row. Preserve original pixel-order ties after flood filling.
			for index in [at-1,at]:
				if index < 0 or index >= row_pixels.size(): continue
				var pixel: int = row_pixels[index]
				var p: Vector2 = grid["points"][pixel]
				var distance: float = p.distance_squared_to(local)
				var earlier: bool = distance == best and chosen.get("id",-1) == part["id"] and pixels(part).find(pixel) < pixels(part).find(chosen_pixel)
				if distance < best or earlier: best = distance; chosen = part; closest = p; chosen_pixel = pixel
	if chosen.is_empty(): return {}
	var bounds: Rect2 = pixel_grid(chosen)["bounds"]
	return {"id":chosen["id"],"local":closest,"uv":(closest-bounds.position)/bounds.size}

func resolve_attachment(value: Dictionary) -> Dictionary:
	var attachment_value: Dictionary = value.duplicate(true)
	for index in MAX_PARTS:
		if not redirects.has(attachment_value.get("id",-1)): break
		var redirect: Dictionary = redirects[attachment_value["id"]]
		var local: Vector2 = attachment_value["local"]
		if redirect["native"] and attachment_value.has("uv"):
			var bounds: Rect2 = redirect["bounds"]
			local = bounds.position+Vector2(attachment_value["uv"])*bounds.size
		var absolute: Vector2 = local/CombatTuning.FIGHTER_SCALE*Vector2(facing,1)+Vector2(redirect["pivot"])
		var chosen: int = -1; var nearest: float = INF; var chosen_pivot := Vector2.ZERO
		var pending: PackedInt32Array = PackedInt32Array(redirect["children"]).duplicate()
		var leaves := PackedInt32Array()
		while not pending.is_empty():
			var child_id: int = pending[-1]; pending.resize(pending.size()-1)
			if redirects.has(child_id): pending.append_array(redirects[child_id]["children"])
			else: leaves.append(child_id)
		for child_id in leaves:
			for part in parts:
				if part["id"] != child_id: continue
				var local_point: Vector2 = (absolute-Vector2(part["pivot"]))*CombatTuning.FIGHTER_SCALE*Vector2(facing,1)
				for pixel in pixels(part):
					var distance: float = local_pixel(pixel,part).distance_squared_to(local_point)
					if distance < nearest: nearest = distance; chosen = child_id; chosen_pivot = part["pivot"]
		if chosen < 0: return {}
		attachment_value = {"id":chosen,"local":(absolute-chosen_pivot)*CombatTuning.FIGHTER_SCALE*Vector2(facing,1)}
	for part in parts:
		if part["id"] != attachment_value.get("id",-1): continue
		var local: Vector2 = attachment_value["local"]
		if not String(part.get("collapse_animation","")).is_empty() and attachment_value.has("uv"):
			var bounds: Rect2 = pixel_grid(part)["bounds"]
			local = bounds.position+Vector2(attachment_value["uv"])*bounds.size
		attachment_value["local"] = local
		return {"attachment":attachment_value,"position":Vector2(part["position"])+local.rotated(part["rotation"]),"rotation":part["rotation"]}
	return {}
