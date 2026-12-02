class_name DuelProjectile
extends RefCounted

var id: int
var round_id: int
var owner: int
var position: Vector2
var velocity: Vector2
var remaining_range: float = CombatTuning.GUN_RANGE
var reflections: int = 0
# Transient fraction of the current physics slice at which this path begins.
var slice_from: float = 0.0

func snapshot() -> Dictionary:
	return {"id": id, "round": round_id, "owner": owner, "position": position, "velocity": velocity, "range": remaining_range,"reflections":reflections}

static func from_snapshot(data: Dictionary) -> DuelProjectile:
	var bullet := DuelProjectile.new()
	bullet.id = int(data["id"])
	bullet.round_id = int(data["round"])
	bullet.owner = int(data["owner"])
	bullet.position = data["position"]
	bullet.velocity = data["velocity"]
	bullet.remaining_range = float(data["range"])
	bullet.reflections = int(data.get("reflections",0))
	return bullet

# Fraction along a segment entering an axis-aligned rectangle. Relative actor
# motion is subtracted by the caller, so this also handles moving targets.
static func rectangle_time(start: Vector2, motion: Vector2, rect: Rect2) -> float:
	var enter: float = 0.0
	var leave: float = 1.0
	for axis in 2:
		if absf(motion[axis]) < 0.000001:
			if start[axis] < rect.position[axis] or start[axis] > rect.end[axis]:
				return -1.0
		else:
			var first: float = (rect.position[axis] - start[axis]) / motion[axis]
			var last: float = (rect.end[axis] - start[axis]) / motion[axis]
			enter = maxf(enter, minf(first, last))
			leave = minf(leave, maxf(first, last))
			if enter > leave:
				return -1.0
	return enter

static func collision_time(relative: Vector2, motion: Vector2, radius: float) -> float:
	var c: float = relative.length_squared() - radius * radius
	if c <= 0:
		return 0.0
	var a: float = motion.length_squared()
	if a < 0.000001:
		return -1.0
	var b: float = 2.0 * relative.dot(motion)
	var discriminant: float = b * b - 4.0 * a * c
	if discriminant < 0:
		return -1.0
	var contact: float = (-b - sqrt(discriminant)) / (2.0 * a)
	return contact if contact >= 0 and contact <= 1 else -1.0
