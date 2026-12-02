class_name CutDamage
extends RefCounted

# Cosmetic geometry only. Neither severity nor detached parts alter damage.
static func pose_bounds(pose: Dictionary) -> Rect2:
	var bounds := Rect2()
	for box in pose.get("boxes",[]): bounds = box if bounds.size == Vector2.ZERO else bounds.merge(box)
	if bounds.size == Vector2.ZERO: bounds = Rect2(-16,-76,32,76)
	return bounds

static func region(point: Vector2, pose: Dictionary, bounds: Rect2 = Rect2()) -> String:
	if bounds.size == Vector2.ZERO: bounds = pose_bounds(pose)
	var height: float = (point.y-bounds.position.y)/bounds.size.y
	if height < 0.22: return "head"
	if height > 0.70: return "leg"
	if height < 0.56 and absf(point.x) > 12: return "arm"
	return "torso"

static func describe(point: Vector2, target_position: Vector2, target_pose: Dictionary, blade: Dictionary, source_position: Vector2, slash: float, progress: float, source_velocity: float = 0.0) -> Dictionary:
	var local := point-target_position
	local.x *= int(target_pose["facing"])
	var bounds: Rect2 = pose_bounds(target_pose)
	var part: String = region(local,target_pose,bounds)
	# Measure the fraction of nearby original body pixels crossed by the
	# remaining committed swing. This is a visual estimate, not damage depth
	# or a recovered First Cut formula. No uncommitted input is consulted.
	var pixels: Array[Vector2] = []
	for box in target_pose.get("boxes",[]):
		for x in range(int(box.position.x),int(box.end.x),2):
			var pixel := Vector2(x+1,box.position.y+1)
			if absf(pixel.y-local.y) <= 8 and region(pixel,target_pose,bounds) == part: pixels.append(pixel)
	var crossed: Dictionary = {}
	var first: Dictionary = SwordMotion.frame_profile(SwordMotion.source_family(slash)+"s",1)
	var last: Dictionary = SwordMotion.frame_profile(SwordMotion.source_family(slash)+"s",2)
	for index in 17:
		var fraction: float = float(index)/16
		var swing: float = lerpf(progress,1,fraction)
		var future: Dictionary = blade.duplicate()
		future["angle"] = SwordMotion.active_angle(slash,swing,blade["angle"])
		future["length"] = lerpf(first["length"],last["length"],swing)
		future["grip"] = Vector2(first["grip"]).lerp(last["grip"],swing)
		if SwordMotion.source_family(slash) != "spr_pmid":
			var middle: Vector2 = SwordMotion.frame_profile("spr_pmid")["grip"]
			future["grip"] = Vector2(first["grip"]).lerp(middle,swing*2) if swing < 0.5 else middle.lerp(last["grip"],(swing-0.5)*2)
		var position := source_position+Vector2(source_velocity*(1-progress)*CombatTuning.KNIFE_SWEEP*fraction,0)
		var ends: Array[Vector2] = SwordGeometry.points(position,future)
		for pixel in pixels:
			var world := target_position+Vector2(pixel.x*int(target_pose["facing"]),pixel.y)
			if SwordGeometry.point_distance(world,ends[0],ends[1]) <= float(future["radius"])+1.0: crossed[pixel] = true
	var depth: float = clampf(float(crossed.size())/maxi(1,pixels.size()),0,1)
	return plan(local,part,depth,slash,target_pose,int(blade["facing"]))

static func plan(point: Vector2, part: String, depth: float, slash: float, pose: Dictionary, direction: int) -> Dictionary:
	var deep: bool = depth >= 0.55
	var animation: String = "spr_pdie2" if part == "head" else ("spr_pdie4" if part == "arm" else ("spr_pdie6" if part == "leg" else "spr_pdie"))
	var mode: String = "native"
	var companion: String = ""
	if deep:
		if part == "head": animation = "spr_pdie5"; companion = "spr_phead"
		# spr_armless also omits the head: it is an incomplete source layer,
		# not a standalone arm-death body. Preserve the struck head/body pixels.
		elif part == "torso" and CombatTuning.cut_family(slash) == 1 and absf(point.y+44) <= 6:
			animation = "spr_pdie3"; companion = "spr_ptop"
		else: mode = "split"
	return {"part":part,"depth":depth,"mode":mode,"animation":animation,"companion":companion,"pose_animation":pose.get("animation","spr_pmid"),"pose_frame":pose.get("frame",0),"facing":pose["facing"],"point":point,"slash":slash,"direction":direction}

static func detached(pixel: Vector2, spec: Dictionary) -> bool:
	var point: Vector2 = spec["point"]
	match String(spec["part"]):
		"head": return pixel.y <= point.y
		"leg": return pixel.y >= point.y
		"arm": return pixel.x >= point.x if point.x >= 0 else pixel.x <= point.x
	# A vertical torso strike splits along its cut; horizontal splits at waist.
	return pixel.x >= point.x if CombatTuning.cut_family(float(spec["slash"])) != 1 else pixel.y <= point.y
