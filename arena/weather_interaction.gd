extends Node2D

signal surface_touched(weather: String, slash: bool)

# Presentation only: observe displayed poses; never write combat or use its RNG.
const MAX_EVENTS: int = 64
const STEP_DISTANCE: float = 18.0
var kind: String = "wind"
var events: Array[Dictionary] = []
var emitted: int = 0
var clock: float = 0.0
var previous_positions: Array[Vector2] = []
var step_distance: Array[float] = []
var previous_attacks: Array[int] = []
var previous_phases: Array[String] = []

func _init() -> void:
	z_index = 1

func reset(weather: String, actors: Array) -> void:
	kind = weather; events.clear(); emitted = 0; clock = 0.0
	sync_actors(actors); queue_redraw()

func sync_actors(actors: Array) -> void:
	previous_positions.clear(); step_distance.clear()
	previous_attacks.clear(); previous_phases.clear()
	for actor in actors:
		previous_positions.append(actor.position); step_distance.append(0.0)
		previous_attacks.append(actor.combat.action_id); previous_phases.append(actor.combat.phase)

func clear(actors: Array) -> void:
	events.clear(); sync_actors(actors); queue_redraw()

func add_event(event_kind: String, point: Vector2, direction: float, length: float = 0.0) -> void:
	if events.size() >= MAX_EVENTS: events.pop_front()
	var duration: float = 2.6 if kind == "snow" and event_kind == "step" else (0.45 if event_kind == "step" else 0.38)
	events.append({"kind":event_kind,"point":point,"direction":direction,"length":length,"born":clock,"duration":duration})
	emitted += 1
	surface_touched.emit(kind,event_kind == "slash")

func advance(delta: float, world_clock: float, actors: Array) -> void:
	var correction: float = world_clock-clock
	if correction < -0.5:
		clear(actors)
	elif correction < 0.0:
		# Host snapshots can slightly correct the locally advanced presentation clock.
		# Preserve visual age and accumulated movement through ordinary LAN jitter.
		for event in events: event["born"] = float(event["born"])+correction
	clock = world_clock
	for index in range(events.size()-1,-1,-1):
		if clock-float(events[index]["born"]) >= float(events[index]["duration"]): events.remove_at(index)
	if delta <= 0.0: return
	if previous_positions.size() != actors.size(): sync_actors(actors)
	for index in actors.size():
		var actor: Fighter = actors[index]
		var offset: Vector2 = actor.position-previous_positions[index]
		var alive: bool = actor.combat.health > 0 and actor.opening_clock < 0
		var grounded: bool = absf(actor.position.y-CombatTuning.FLOOR_Y) < 4.0
		if offset.length() > 96.0 or not alive or not grounded:
			step_distance[index] = 0.0
		else:
			step_distance[index] += absf(offset.x)
			if step_distance[index] >= STEP_DISTANCE:
				add_event("step",Vector2(actor.position.x,CombatTuning.FLOOR_Y+2),signf(offset.x))
				step_distance[index] = fposmod(step_distance[index],STEP_DISTANCE)
		if alive and actor.combat.phase == "knife_active" and (previous_attacks[index] != actor.combat.action_id or previous_phases[index] != "knife_active"):
			var pose: Dictionary = SwordMotion.sample(actor.combat,actor.velocity.x)
			var points: Array[Vector2] = SwordGeometry.points(actor.position,pose)
			add_event("slash",points[0].lerp(points[1],0.6),actor.combat.facing,points[0].distance_to(points[1]))
		previous_positions[index] = actor.position
		previous_attacks[index] = actor.combat.action_id; previous_phases[index] = actor.combat.phase
	queue_redraw()

func _draw() -> void:
	for event in events:
		var age: float = maxf(0.0,clock-float(event["born"]))
		var point: Vector2 = event["point"]
		var direction: float = event["direction"]
		if event["kind"] == "slash":
			draw_wake(point,age,direction)
		else:
			draw_step(point,age,direction,float(event["duration"]))

func feedback_color(alpha: float) -> Color:
	if kind == "snow": return Color(0.89,0.96,1.0,alpha)
	if kind in ["storm","rain","waterfall"]: return Color(0.68,0.85,0.99,alpha)
	if kind == "fog": return Color(0.81,0.87,0.93,alpha)
	if kind == "motes": return Color(0.97,0.86,0.63,alpha)
	return Color(0.68,0.65,0.42,alpha)

func draw_step(point: Vector2, age: float, direction: float, duration: float) -> void:
	if kind == "snow":
		var imprint := Color(0.37,0.49,0.62,(1.0-age/duration)*0.30)
		draw_rect(Rect2((point+Vector2(-3,-1)).round(),Vector2(6,2)),imprint)
	if kind in ["rain","storm","waterfall"]:
		var ripple: float = age/0.45
		draw_ellipse(point,3.0+ripple*11.0,1.0+ripple*2.0,feedback_color((1.0-ripple)*0.12))
	if age >= 0.45: return
	var fade: float = 1.0-age/0.45
	if kind in ["fog","dust","waterfall"]:
		for layer in 3:
			var offset := Vector2((layer-1)*5.0-direction*age*15.0,-2.0-age*5.0)
			draw_ellipse(point+offset,4.0+age*14.0,1.4+age*3.0,feedback_color(fade*0.075))
	for index in 7:
		var spread: float = (index-3)*9.0
		var offset := Vector2(spread*age-direction*age*12.0,-sin(age/0.45*PI)*(3.0+index%3*2.0))
		var color_value: Color = feedback_color(fade*(0.75 if kind == "snow" else 0.48))
		var size_value := Vector2(2,1) if kind in ["snow","wind","dust"] else Vector2(1,2)
		draw_rect(Rect2((point+offset).round(),size_value),color_value)

func draw_wake(point: Vector2, age: float, direction: float) -> void:
	var fade: float = maxf(0.0,1.0-age/0.38)
	if kind in ["fog","dust","waterfall"]:
		draw_ellipse(point+Vector2(direction*age*28.0,0),8.0+age*18.0,2.0+age*7.0,feedback_color(fade*0.09))
	# Short detached droplets/powder, never a second sword outline.
	for index in 10:
		var phase: float = index*0.71
		var offset := Vector2(direction*(3.0+index*2.0+age*32.0),sin(phase)*(3.0+age*18.0)+age*10.0)
		var size_value := Vector2(1,2) if kind in ["rain","storm","waterfall"] else Vector2(2,1)
		draw_rect(Rect2((point+offset).round(),size_value),feedback_color(fade*0.62))
