class_name BloodSpray
extends RefCounted

# Bounded, event-seeded adaptation. Physical wounds belong to host corpse IDs.
const MAX_DROPS: int = 480
const MAX_STAINS: int = 256
var drops: Array[Dictionary] = []
var stains: Array[Dictionary] = []
var emitters: Array[Dictionary] = []
var pool: Array[Dictionary] = []
var stain_cells: Dictionary = {}
var stain_cursor: int = 0

func _init() -> void:
	for index in MAX_DROPS: pool.append({})

func reset() -> void:
	for drop in drops: pool.append(drop)
	drops.clear(); stains.clear(); emitters.clear(); stain_cells.clear(); stain_cursor = 0

func add_drop(point: Vector2,velocity: Vector2,rng: RandomNumberGenerator,delay: float = 0.0) -> void:
	if pool.is_empty(): return
	var drop: Dictionary = pool.pop_back()
	drop.merge({"position":point,"previous":point,"velocity":velocity,"age":-delay,"time":2.5,"size":rng.randi_range(1,3),"animation":["spr_blood","spr_blood2","spr_blood3"][rng.randi_range(0,2)],"shape":rng.randi_range(0,4)},true)
	drops.append(drop)

func emit(data: Dictionary,actors: Array[Fighter]) -> void:
	var source: int = int(data.get("source",0))
	var target: int = int(data.get("target",1))
	if source not in [0,1] or target not in [0,1]: return
	var spec: Dictionary = data.get("death_visual",{})
	var direction: int = int(spec.get("direction",actors[source].combat.facing))
	var slash: float = float(spec.get("slash",actors[source].combat.slash_angle))
	var graze: bool = data["result"] == "corpse_hit"
	var severity: float = float(spec.get("depth",0.65))
	var point: Vector2 = data["position"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data["event"])+int(data["round"])*4099
	var gun: bool = data.get("kind","") == "gun"
	var axis := Vector2(direction*245,-80)
	if CombatTuning.cut_family(slash) == 0: axis = Vector2(direction*180,15)
	elif CombatTuning.cut_family(slash) == 2: axis = Vector2(direction*165,-240)
	var amount: int = 8 if graze else 32+int(severity*32)
	if gun:
		axis = Vector2(data.get("velocity",Vector2(direction,0))).normalized()*125+Vector2(0,-25)
		amount = 18
	for index in amount:
		var spread: float = 0.20 if gun else 0.42
		var speed: Vector2 = axis.rotated(rng.randf_range(-spread,spread))*rng.randf_range(0.3,1.3)
		if gun and index < 6: speed *= -0.45
		if index%7 == 0 and not graze and not gun: speed = Vector2(rng.randf_range(-55,55),rng.randf_range(-300,-180))
		if graze: speed *= 0.35
		add_drop(point+Vector2(rng.randf_range(-1,1),rng.randf_range(-1,1)),speed,rng,rng.randf_range(0,0.06))
		if gun and not drops.is_empty(): drops.back()["size"] = 1
	if graze or emitters.size() >= 12: return
	var wound: Dictionary = data.get("wound",{})
	var normal: Vector2 = wound.get("normal",Vector2(0,-1) if spec.get("part","") == "head" else axis.normalized())
	var duration: float = 1.25 if spec.get("part","") == "head" else 0.9
	var jet: Vector2 = normal.normalized()*(410 if spec.get("part","") == "head" else 300)
	if jet.y > -50: jet.y -= 110
	if gun: duration = 0.65; jet = Vector2(direction*15,25)
	emitters.append({"target":target,"attachment":wound.duplicate(true),"pending":0.30,"remaining":duration,"duration":duration,"clock":0.0,"axis":jet,"rng":rng,"position":point,"gun":gun,"interval":0.065 if gun else 1.0/40})
	if wound.is_empty(): emitters.back()["attachment"] = attach(point,actors[target])

func attach(point: Vector2,actor: Fighter) -> Dictionary:
	return actor.corpse.attachment(point-actor.position)

func advance(delta: float,actors: Array[Fighter]) -> void:
	for index in range(emitters.size()-1,-1,-1):
		var emitter: Dictionary = emitters[index]
		emitter["remaining"] -= delta
		var actor: Fighter = actors[int(emitter["target"])]
		if emitter["attachment"].is_empty():
			emitter["attachment"] = attach(emitter["position"],actor)
			if emitter["attachment"].is_empty():
				emitter["pending"] -= delta
				if float(emitter["pending"]) <= 0: emitters.remove_at(index)
				continue
		var binding: Dictionary = actor.corpse.resolve_attachment(emitter["attachment"])
		if binding.is_empty():
			# Await a cross-channel snapshot; never bind an explicit ID to a
			# different corpse merely because it happens to be nearby.
			emitter["pending"] -= delta
			if float(emitter["pending"]) <= 0: emitters.remove_at(index)
			continue
		emitter["attachment"] = binding["attachment"]
		emitter["pending"] = 0.30
		emitter["position"] = actor.position+Vector2(binding["position"])
		if float(emitter["remaining"]) <= 0: emitters.remove_at(index); continue
		emitter["clock"] += delta
		var interval: float = emitter.get("interval",1.0/55)
		while float(emitter["clock"]) >= interval:
			emitter["clock"] -= interval
			var rng: RandomNumberGenerator = emitter["rng"]
			var pressure: float = pow(clampf(float(emitter["remaining"])/float(emitter["duration"]),0,1),0.65)
			var jet: Vector2 = Vector2(emitter["axis"]).rotated(float(binding["rotation"]))
			add_drop(emitter["position"],jet.rotated(rng.randf_range(-0.10,0.10))*pressure*rng.randf_range(0.88,1.08),rng)
			if emitter.get("gun",false) and not drops.is_empty(): drops.back()["size"] = 1
	for index in range(drops.size()-1,-1,-1):
		var drop: Dictionary = drops[index]
		drop["age"] += delta
		if float(drop["age"]) < 0: continue
		drop["time"] -= delta
		drop["previous"] = drop["position"]
		drop["velocity"] += Vector2(0,720)*delta
		drop["velocity"].x *= exp(-0.20*delta)
		drop["position"] += drop["velocity"]*delta
		if drop["position"].y >= CombatTuning.FLOOR_Y-1:
			var from: Vector2 = drop["previous"]
			var to: Vector2 = drop["position"]
			var fraction: float = clampf((CombatTuning.FLOOR_Y-1-from.y)/maxf(0.001,to.y-from.y),0,1)
			var landing: Vector2 = from.lerp(to,fraction)
			landing.y = CombatTuning.FLOOR_Y-1
			add_stain(landing,drop)
			drop["time"] = 0.0
		if float(drop["time"]) <= 0:
			pool.append(drop)
			drops[index] = drops.back(); drops.pop_back()

func add_stain(position: Vector2,drop: Dictionary) -> void:
	var cell: int = floori(position.x/4)
	if stain_cells.has(cell):
		var stain: Dictionary = stains[stain_cells[cell]]
		stain["width"] = minf(12,float(stain["width"])+0.5)
		stain["pattern"] |= 1 << ((int(drop["shape"])+int(drop["size"]))%8)
		return
	var stain := {"position":position.round(),"width":clampf(absf(float(drop["velocity"].x))*0.015+int(drop["size"]),2,10),"shade":int(drop["size"])%3,"pattern":85 | (1 << int(drop["shape"])),"cell":cell}
	var index: int = stains.size()
	if index >= MAX_STAINS:
		index = stain_cursor; stain_cursor = (stain_cursor+1)%MAX_STAINS
		stain_cells.erase(stains[index]["cell"]); stains[index] = stain
	else: stains.append(stain)
	stain_cells[cell] = index
