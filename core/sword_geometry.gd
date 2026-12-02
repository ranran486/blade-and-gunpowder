class_name SwordGeometry
extends RefCounted

static func points(position: Vector2, pose: Dictionary) -> Array[Vector2]:
	var grip: Vector2 = pose["grip"]
	var tip: Vector2 = grip + Vector2.from_angle(pose["angle"])*float(pose["length"])
	grip.x *= int(pose["facing"]); tip.x *= int(pose["facing"])
	return [position+grip,position+tip]

static func at(before: Dictionary, after: Dictionary, time: float) -> Dictionary:
	if before.get("linear_cut",false) or after.get("linear_cut",false):
		var grip: Vector2 = Vector2(before["grip"]).lerp(after["grip"],time)
		var tip: Vector2 = (Vector2(before["grip"])+Vector2.from_angle(before["angle"])*float(before["length"])).lerp(Vector2(after["grip"])+Vector2.from_angle(after["angle"])*float(after["length"]),time)
		return {"grip":grip,"angle":(tip-grip).angle(),"length":tip.distance_to(grip),"radius":lerpf(before.get("radius",CombatTuning.SWORD_RADIUS),after.get("radius",CombatTuning.SWORD_RADIUS),time),"facing":after["facing"]}
	return {"grip": Vector2(before["grip"]).lerp(after["grip"],time),"angle":lerp_angle(before["angle"],after["angle"],time),"length":lerpf(before["length"],after["length"],time),"radius":lerpf(before.get("radius",CombatTuning.SWORD_RADIUS),after.get("radius",CombatTuning.SWORD_RADIUS),time),"facing":after["facing"]}

static func world_box(position: Vector2,pose: Dictionary,box: Rect2) -> Rect2:
	return Rect2(position+Vector2(box.position.x if int(pose["facing"]) > 0 else -box.end.x,box.position.y),box.size)

static func merge_body_rows(boxes: Array) -> Array[Rect2]:
	# Exact rectangle union: only join adjacent rows with identical extents.
	# Keep the original boxes for contact-point edge/tie ordering.
	var result: Array[Rect2] = []
	for rectangle: Rect2 in boxes:
		if not result.is_empty():
			var previous: Rect2 = result.back()
			if previous.position.x == rectangle.position.x and previous.size.x == rectangle.size.x and previous.end.y == rectangle.position.y:
				previous.size.y += rectangle.size.y
				result[result.size()-1] = previous
				continue
		result.append(rectangle)
	return result

static func cache_body_rows(boxes: Array) -> Dictionary:
	var merged: Array[Rect2] = merge_body_rows(boxes)
	var bounds: Rect2 = merged[0] if not merged.is_empty() else Rect2()
	var ordered: bool = true
	for index in merged.size():
		bounds = bounds.merge(merged[index])
		if index > 0 and (merged[index].position.y < merged[index-1].position.y or merged[index].end.y < merged[index-1].end.y): ordered = false
	return {"distance_boxes":merged,"distance_source_boxes":boxes,"distance_bounds":bounds,"distance_ordered":ordered}

static func body_distance(a: Vector2,b: Vector2,position: Vector2,pose: Dictionary,tolerance: float) -> float:
	var boxes: Array = pose.get("boxes",[])
	if boxes.is_empty(): return polygon_distance(a,b,body(position,pose))
	# A sampled native pose shares this immutable cache. Custom caller poses
	# and modified box arrays continue through the original row path.
	var cached: Dictionary = pose.get("distance_cache",pose if pose.has("distance_boxes") else pose.get("native",pose))
	var use_cache: bool = cached.has("distance_boxes") and cached.get("distance_source_boxes",[]) == boxes
	if use_cache: boxes = cached["distance_boxes"]
	var bounds := Rect2(a,Vector2.ZERO).expand(b).grow(tolerance+0.001)
	if use_cache and not bounds.intersects(world_box(position,pose,cached["distance_bounds"]),true): return INF
	var ordered: bool = use_cache and bool(cached["distance_ordered"])
	var first: int = 0
	if ordered:
		# Bullet prediction makes thousands of point probes at one height.
		# Binary-search ordered row ends, retaining the original world-space
		# float operations and exact per-rectangle intersection test below.
		var upper: int = boxes.size()
		while first < upper:
			var middle: int = (first+upper)/2
			if world_box(position,pose,boxes[middle]).end.y < bounds.position.y: first = middle+1
			else: upper = middle
	var closest: float = INF
	for index in range(first,boxes.size()):
		var rectangle: Rect2 = world_box(position,pose,boxes[index])
		if ordered and rectangle.position.y > bounds.end.y: break
		if not bounds.intersects(rectangle,true): continue
		closest = minf(closest,rectangle_distance(a,b,rectangle))
		if closest <= tolerance: return closest
	return closest

static func rectangle_distance(a: Vector2,b: Vector2,rectangle: Rect2) -> float:
	# Exact segment/AABB distance, avoiding four allocated polygon edges and
	# sixteen square roots for every occupied body row on a lethal sweep.
	var left: Vector2 = rectangle.position
	var right: Vector2 = rectangle.end
	# Bullet-body sweeps query points. This is the same clamped squared
	# distance and sqrt as the general segment path, without edge work.
	if a == b: return sqrt(a.distance_squared_to(a.clamp(left,right)))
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

static func point_distance(point: Vector2, a: Vector2, b: Vector2) -> float:
	var length: float = a.distance_squared_to(b)
	return point.distance_to(a+(b-a)*clampf((point-a).dot(b-a)/length,0,1)) if length > 0.00001 else point.distance_to(a)

static func segment_distance(a: Vector2,b: Vector2,c: Vector2,d: Vector2) -> float:
	var denominator: float = (b-a).cross(d-c)
	if absf(denominator) > 0.00001:
		var one: float = (c-a).cross(d-c)/denominator
		var two: float = (c-a).cross(b-a)/denominator
		if one >= 0 and one <= 1 and two >= 0 and two <= 1: return 0
	return minf(minf(point_distance(a,c,d),point_distance(b,c,d)),minf(point_distance(c,a,b),point_distance(d,a,b)))

static func contact_point(a: Vector2,b: Vector2,c: Vector2,d: Vector2) -> Vector2:
	var intersection: Variant = Geometry2D.segment_intersects_segment(a,b,c,d)
	if intersection is Vector2: return intersection
	var best: float = INF
	var result: Vector2 = a
	for pair in [[a,c,d],[b,c,d],[c,a,b],[d,a,b]]:
		var point: Vector2 = pair[0]
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(point,pair[1],pair[2])
		var distance: float = point.distance_squared_to(closest)
		if distance < best:
			best = distance
			result = (point+closest)/2
	return result

# Compatibility entry points for diagnostic callers; blur masks never collide.
static func slash_regions(a0: Vector2,a1: Vector2,ap: Dictionary,aq: Dictionary,b0: Vector2,b1: Vector2,bp: Dictionary,bq: Dictionary,lower: float,upper: float,tolerance: float=0.0) -> Dictionary:
	return swords(a0,a1,ap,aq,b0,b1,bp,bq,lower,upper,tolerance)

static func slash_body(a0: Vector2,a1: Vector2,ap: Dictionary,aq: Dictionary,b0: Vector2,b1: Vector2,bp: Dictionary,bq: Dictionary,lower: float=0,upper: float=1) -> Dictionary:
	return sword_body(a0,a1,ap,aq,b0,b1,bp,bq,lower,upper)

static func polygon_distance(a: Vector2,b: Vector2,polygon: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(a,polygon) or Geometry2D.is_point_in_polygon(b,polygon): return 0
	var result: float = INF
	for index in polygon.size(): result = minf(result,segment_distance(a,b,polygon[index],polygon[(index+1)%polygon.size()]))
	return result

static func body(position: Vector2,pose: Dictionary) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for point in pose["body"]: polygon.append(position+Vector2(point.x*int(pose["facing"]),point.y))
	return polygon

static func blade_travel(p0: Vector2,p1: Vector2,previous: Dictionary,current: Dictionary) -> float:
	return p0.distance_to(p1)+Vector2(previous["grip"]).distance_to(current["grip"])+absf(float(previous["length"])-float(current["length"]))+maxf(previous["length"],current["length"])*absf(angle_difference(previous["angle"],current["angle"]))

static func subdivisions(a0: Vector2,a1: Vector2,ap: Dictionary,aq: Dictionary,b0: Vector2,b1: Vector2,bp: Dictionary,bq: Dictionary) -> int:
	# Sum both bodies' travel; do not cap steps and miss fast relative motion.
	return maxi(2,ceili((blade_travel(a0,a1,ap,aq)+blade_travel(b0,b1,bp,bq))/CombatTuning.SWORD_SWEEP_STEP))

static func first_contact(touches: Callable,steps: int,lower: float,upper: float) -> float:
	if lower > upper: return INF
	# Include exact window boundaries, even when shorter than a sample spacing.
	var count: int = maxi(1,ceili(steps*(upper-lower)))
	var previous: float = lower
	for index in count+1:
		var time: float = lerpf(lower,upper,float(index)/count)
		if touches.call(time):
			if index == 0: return time
			# Refine entry time so an earlier body contact wins over a later sword.
			for iteration in 12:
				var middle: float = (previous+time)*0.5
				if touches.call(middle): time = middle
				else: previous = middle
			return time
		previous = time
	return INF

static func swords(a0: Vector2,a1: Vector2,ap: Dictionary,aq: Dictionary,b0: Vector2,b1: Vector2,bp: Dictionary,bq: Dictionary,lower: float=0,upper: float=1,tolerance: float=0.0) -> Dictionary:
	var touches: Callable = func(time: float) -> bool:
		var pa: Dictionary = at(ap,aq,time)
		var pb: Dictionary = at(bp,bq,time)
		var a: Array[Vector2] = points(a0.lerp(a1,time),pa)
		var b: Array[Vector2] = points(b0.lerp(b1,time),pb)
		return segment_distance(a[0],a[1],b[0],b[1]) <= float(pa["radius"])+float(pb["radius"])+tolerance
	var time: float = first_contact(touches,subdivisions(a0,a1,ap,aq,b0,b1,bp,bq),lower,upper)
	if time == INF: return {}
	var pa: Dictionary = at(ap,aq,time)
	var pb: Dictionary = at(bp,bq,time)
	var a: Array[Vector2] = points(a0.lerp(a1,time),pa)
	var b: Array[Vector2] = points(b0.lerp(b1,time),pb)
	return {"time":time,"position":contact_point(a[0],a[1],b[0],b[1]),"a_angle":pa["angle"],"b_angle":pb["angle"]}

static func body_contact_point(a: Vector2,b: Vector2,position: Vector2,pose: Dictionary) -> Vector2:
	var best: float = INF
	var result: Vector2 = a
	var polygons: Array[PackedVector2Array] = []
	for box in pose.get("boxes",[]):
		var rectangle: Rect2 = world_box(position,pose,box)
		polygons.append(PackedVector2Array([rectangle.position,Vector2(rectangle.end.x,rectangle.position.y),rectangle.end,Vector2(rectangle.position.x,rectangle.end.y)]))
	if polygons.is_empty(): polygons.append(body(position,pose))
	for polygon in polygons:
		if not pose.get("boxes",[]).is_empty() and rectangle_distance(a,b,Rect2(polygon[0],polygon[2]-polygon[0])) >= best: continue
		for index in polygon.size():
			var c: Vector2 = polygon[index]
			var d: Vector2 = polygon[(index+1)%polygon.size()]
			var distance: float = segment_distance(a,b,c,d)
			if distance < best:
				best = distance
				result = contact_point(a,b,c,d)
	return result

static func sword_body(a0: Vector2,a1: Vector2,ap: Dictionary,aq: Dictionary,b0: Vector2,b1: Vector2,bp: Dictionary,bq: Dictionary,lower: float=0,upper: float=1) -> Dictionary:
	# Target blade rotation is irrelevant to its discrete pixel-row body.
	var travel: float = blade_travel(a0-b0,a1-b1,ap,aq)
	var steps: int = maxi(2,ceili(travel/CombatTuning.SWORD_SWEEP_STEP))
	# Body rows are discrete source frames; split at their pose transition.
	for half in 2:
		var start: float = maxf(lower,0.0 if half == 0 else 0.5)
		var end: float = minf(upper,0.5-0.000001 if half == 0 else 1.0)
		var target: Dictionary = bp if half == 0 else bq
		var touches: Callable = func(time: float) -> bool:
			var pa: Dictionary = at(ap,aq,time)
			var a: Array[Vector2] = points(a0.lerp(a1,time),pa)
			# Keep occupied source pixels intact; remove most of the lethal
			# capsule fringe outside the visible body. Corpses/bullets keep theirs.
			var radius: float = maxf(0.0,float(pa["radius"])-CombatTuning.BODY_GRAZE_MARGIN)
			return body_distance(a[0],a[1],b0.lerp(b1,time),target,radius) <= radius
		var time: float = first_contact(touches,steps,start,end)
		if time != INF:
			var a: Array[Vector2] = points(a0.lerp(a1,time),at(ap,aq,time))
			return {"time":time,"position":body_contact_point(a[0],a[1],b0.lerp(b1,time),target)}
	return {}

static func bullet_sword(start: Vector2,end: Vector2,p0: Vector2,p1: Vector2,previous: Dictionary,current: Dictionary,lower: float=0,upper: float=1,tolerance: float=0.0) -> float:
	var steps: int = maxi(subdivisions(p0,p1,previous,current,p0,p1,previous,current),ceili(start.distance_to(end)/CombatTuning.SWORD_SWEEP_STEP))
	var touches: Callable = func(time: float) -> bool:
		var pose: Dictionary = at(previous,current,time)
		var blade: Array[Vector2] = points(p0.lerp(p1,time),pose)
		return point_distance(start.lerp(end,time),blade[0],blade[1]) <= CombatTuning.BULLET_RADIUS+float(pose["radius"])+tolerance
	# Only callers resolving active bullet cuts pass the additional margin.
	# Include short active-window edges and refine the earliest cut contact.
	return first_contact(touches,steps,lower,upper)

static func bullet_body(start: Vector2,end: Vector2,p0: Vector2,p1: Vector2,previous: Dictionary,current: Dictionary,lower: float=0,upper: float=1) -> float:
	var steps: int = maxi(2,ceili((start.distance_to(end)+p0.distance_to(p1))/CombatTuning.SWORD_SWEEP_STEP))
	var count: int = maxi(1,ceili(steps*(upper-lower)))
	for index in count+1:
		var time: float = lerpf(lower,upper,float(index)/count)
		var point: Vector2 = start.lerp(end,time)
		if body_distance(point,point,p0.lerp(p1,time),previous if time < 0.5 else current,CombatTuning.BULLET_RADIUS) <= CombatTuning.BULLET_RADIUS: return time
	return INF
