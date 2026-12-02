class_name DuelSimulation
extends RefCounted

signal effect(data: Dictionary)
var actors: Array[Fighter] = []
var projectiles: Array[DuelProjectile] = []
var round_id: int = 1
var projectile_serial: int = 0
var event_serial: int = 0
var spread_rng := RandomNumberGenerator.new()
var bullet_context: Dictionary = {}
var return_candidates: Array[Dictionary] = []
var bullet_evasion_windows: Array[Vector2] = [Vector2(2,-1),Vector2(2,-1)]
var reload_context: Dictionary = {}

func step(delta: float, commands: Array[Dictionary]) -> void:
	# Fixed-size slices prevent test/tools with a large delta skipping active windows.
	var left: float = delta
	var first: bool = true
	while left > 0.000001:
		var slice: float = minf(left, 1.0 / 60.0)
		var inputs: Array[Dictionary] = []
		for command in commands:
			var input: Dictionary = command.duplicate()
			if not first:
				input["knife"] = false
				input["gun"] = false
				input["reload"] = false
				input["dodge"] = false
				input["step"] = 0.0
			inputs.append(input)
		var ended_before: bool = actors[0].combat.health <= 0 or actors[1].combat.health <= 0
		if ended_before:
			step_aftermath(slice,inputs)
		else: step_slice(slice, inputs)
		left -= slice
		first = false
		# Preserve a lethal slice boundary; remaining time is never used for a
		# second score or additional living damage after the result is fixed.
		if not ended_before and (actors[0].combat.health <= 0 or actors[1].combat.health <= 0): break

func step_aftermath(delta: float,commands: Array[Dictionary]) -> void:
	reload_context.clear()
	var starts: Array[Vector2] = [actors[0].position,actors[1].position]
	var old_poses: Array[Dictionary] = [SwordMotion.sample(actors[0].combat),SwordMotion.sample(actors[1].combat)]
	var intervals: Array[Vector2] = [Vector2(1,0),Vector2(1,0)]
	for index in 2:
		var actor: Fighter = actors[index]
		if actor.combat.health <= 0: continue
		var target: Fighter = actors[1-index]
		var previous: Dictionary = actor.combat.snapshot()
		var old: Dictionary = SwordMotion.sample(actor.combat,actor.velocity.x)
		var start: Vector2 = actor.position
		if actor.combat.phase == "idle" and actor.combat.step_remaining <= 0: actor.combat.facing = 1 if target.position.x > actor.position.x else -1
		var input: Dictionary = commands[index].duplicate()
		input["gun"] = false
		input["reload"] = false
		actor.combat.cancel_reload()
		input["bullet_dodge_lunge"] = false # No forward attack after the opponent has died.
		actor.combat.gun_queued = false
		if actor.combat.phase == "gun_startup":
			actor.combat.phase = "gun_recovery"
			actor.combat.gun_last_fire = CombatTuning.GUN_STARTUP
			actor.combat.gun_clock = CombatTuning.GUN_STARTUP+CombatTuning.GUN_HOLSTER_START
		actor.combat.advance(delta,input)
		bullet_evasion_windows[index] = bullet_evasion_interval(previous,actor.combat.snapshot(),delta)
		actor.control_axis = float(input.get("move",0))
		actor.advance_movement(delta)
		emit_motion(index,previous,delta)
		var interval: Vector2 = active_interval(previous,actor.combat.snapshot(),delta)
		intervals[index] = interval
		if interval.x <= interval.y and not target.corpse.parts.is_empty():
			var current: Dictionary = SwordMotion.sample(actor.combat,actor.velocity.x)
			var hit: Dictionary = target.corpse.contact(start-target.position,actor.position-target.position,old,current,interval.x,interval.y,actor.combat.action_id)
			if not hit.is_empty():
				var severed: bool = target.corpse.strike(hit)
				if target.corpse.impact_changed: emit_effect("knife",index,1-index,"sever" if severed else "corpse_hit",target.position+Vector2(hit["position"]),{"wound":target.corpse.wound.duplicate(true)})
	if not projectiles.is_empty():
		var poses: Array[Dictionary] = [SwordMotion.sample(actors[0].combat),SwordMotion.sample(actors[1].combat)]
		var candidates: Array[Dictionary] = []
		append_bullet_contacts(delta,starts,old_poses,poses,intervals,candidates)
		resolve_candidates(candidates,delta)
		advance_projectiles(delta)
	for index in 2:
		var body: CorpseBody = actors[index].corpse
		var grounded: Dictionary = {}
		for part in body.parts: grounded[part["id"]] = part["grounded"]
		body.advance(delta)
		for part in body.parts:
			if part["grounded"] and not bool(grounded.get(part["id"],false)):
				emit_effect("motion",index,index,"sword_drop" if part["role"] == "weapon" else "fall",actors[index].position+Vector2(part["position"]))

func emit_motion(index: int,previous: Dictionary,_delta: float) -> void:
	var actor: Fighter = actors[index]
	if actor.combat.health <= 0: return
	if actor.combat.phase == "knife_startup" and previous["phase"] != "knife_startup" and float(previous["counter"]) > 0:
		emit_effect("motion",index,index,"counter",actor.position+Vector2(0,-40))
	if actor.combat.phase == "knife_active" and previous["phase"] != "knife_active":
		emit_effect("motion",index,index,"swing",actor.position+Vector2(0,-40))
	if (previous["posture"] == "stand" and actor.combat.posture.ends_with("enter")) or (actor.combat.cutting_bullet and not bool(previous.get("cutting_bullet",false))):
		emit_effect("motion",index,index,"dodge",actor.position)
	var stride: float = CombatTuning.WALK_CYCLE_DISTANCE/2
	if actor.combat.phase == "idle" and int(float(previous["walk_distance"])/stride) != int(actor.combat.walk_distance/stride):
		emit_effect("motion",index,index,"step",actor.position)

func step_slice(delta: float, commands: Array[Dictionary]) -> void:
	reload_context.clear()
	var dodge_types: Array[String] = []
	var dodge_durations: Array[float] = []
	for index in 2:
		var enemy: CombatState = actors[1-index].combat
		dodge_types.append("sidestep" if enemy.health > 0 and enemy.phase in ["knife_startup","knife_active"] and SwordMotion.source_family(enemy.slash_angle) != "spr_pmid" else "crouch")
		dodge_durations.append(CombatTuning.AUTO_DODGE_HOLD if enemy.health > 0 and enemy.phase in ["knife_startup","knife_active"] else CombatTuning.EMPTY_DODGE_HOLD)
	var starts: Array[Vector2] = [actors[0].position, actors[1].position]
	var before: Array[Dictionary] = []
	var old_poses: Array[Dictionary] = []
	var poses: Array[Dictionary] = []
	var intervals: Array[Vector2] = []
	var guards: Array[Vector2] = []
	var fired: Array[int] = []
	for index in 2:
		var actor: Fighter = actors[index]
		if actor.combat.phase == "idle" and actor.combat.step_remaining <= 0:
			actor.combat.facing = 1 if actors[1 - index].position.x > actor.position.x else -1
		before.append(actor.combat.snapshot())
		if actor.combat.phase == "reload":
			reload_context[index] = {"clock":actor.combat.reload_clock,"ammo":actor.combat.ammo,"delta":delta}
		old_poses.append(SwordMotion.sample(actor.combat,actor.velocity.x))
		var command: Dictionary = commands[index].duplicate()
		command["dodge_kind"] = dodge_types[index]
		command["dodge_duration"] = dodge_durations[index]
		# Distance is host-owned, including when a buffered request executes.
		command["bullet_dodge_lunge"] = absf(starts[0].x-starts[1].x) <= CombatTuning.BULLET_EVADE_LUNGE_RANGE
		if "gun" in actor.combat.advance(delta, command):
			fired.append(index)
		bullet_evasion_windows[index] = bullet_evasion_interval(before[index],actor.combat.snapshot(),delta)
		actor.control_axis = float(commands[index].get("move", 0.0))
		actor.advance_movement(delta)
		poses.append(SwordMotion.sample(actor.combat,actor.velocity.x))
		intervals.append(active_interval(before[index],actor.combat.snapshot(),delta))
		guards.append(guard_interval(before[index],actor.combat.snapshot(),delta))
	separate_actors()
	for index in 2:
		var actor: Fighter = actors[index]
		if actor.combat.phase == "idle" and actor.combat.posture == "stand":
			actor.combat.walk_distance = fmod(float(before[index]["walk_distance"])+absf(actor.position.x-starts[index].x),CombatTuning.WALK_CYCLE_DISTANCE)
		if is_equal_approx(actor.position.x,starts[index].x): actor.velocity.x = 0.0
		# Separation and arena limits can stop a step or change its animation
		# phase. Resolve contact against the exact pose the renderer will show.
		poses[index] = SwordMotion.sample(actor.combat,actor.velocity.x)
		emit_motion(index,before[index],delta)
	for index in 2:
		if absf(actors[index].combat.recoil_step) > 0.000001: push_actor(index,actors[index].combat.recoil_step)
	var candidates: Array[Dictionary] = []
	var common := Vector2(maxf(intervals[0].x,intervals[1].x),minf(intervals[0].y,intervals[1].y))
	var shared_contact: Dictionary = {}
	if common.x <= common.y and weapon_present(actors[0].combat) and weapon_present(actors[1].combat):
		shared_contact = SwordGeometry.swords(starts[0],actors[0].position,old_poses[0],poses[0],starts[1],actors[1].position,old_poses[1],poses[1],common.x,common.y)
	for index in 2:
		var source: Fighter = actors[index]
		var target_index: int = 1-index
		var target: Fighter = actors[target_index]
		if intervals[index].x > intervals[index].y or source.combat.hit_targets.has(target_index): continue
		if source.position.distance_to(target.position) > 220: continue
		var duck: Vector2 = duck_interval(before[target_index],target.combat.snapshot(),delta) if SwordMotion.source_family(source.combat.slash_angle) == "spr_pmid" else sidestep_interval(before[target_index],target.combat.snapshot(),delta)
		for window in subtract_interval(intervals[index],duck):
			# Physical contact is independent of defense eligibility and height labels.
			if weapon_present(target.combat):
				var contact: Dictionary = {}
				if duck.x > duck.y and common.x <= window.x and common.y >= window.y:
					if not shared_contact.is_empty() and float(shared_contact["time"]) >= window.x and float(shared_contact["time"]) <= window.y:
						contact = shared_contact.duplicate()
						if index == 1:
							contact["a_angle"] = shared_contact["b_angle"]
							contact["b_angle"] = shared_contact["a_angle"]
				else:
					contact = SwordGeometry.swords(starts[index],source.position,old_poses[index],poses[index],starts[target_index],target.position,old_poses[target_index],poses[target_index],window.x,window.y)
				# Forgiveness belongs only to a live frontal guard, never to
				# recovery, an attacking clash, a corpse or a blade behind the body.
				var guard_start: float = maxf(window.x,guards[target_index].x)
				var guard_end: float = minf(window.y,guards[target_index].y)
				if guard_start <= guard_end:
					var assist: Dictionary = SwordGeometry.swords(starts[index],source.position,old_poses[index],poses[index],starts[target_index],target.position,old_poses[target_index],poses[target_index],guard_start,guard_end,CombatTuning.GUARD_MARGIN)
					if not assist.is_empty():
						var at_time: float = float(assist["time"])
						var front: bool = (starts[index].lerp(source.position,at_time).x-starts[target_index].lerp(target.position,at_time).x)*target.combat.facing > 0
						var attacking: bool = at_time >= intervals[target_index].x and at_time <= intervals[target_index].y
						if front and not attacking and (contact.is_empty() or at_time < float(contact["time"])): contact = assist
				if not contact.is_empty():
					var time: float = contact["time"]
					var target_active: bool = time >= intervals[target_index].x and time <= intervals[target_index].y
					var frontal: bool = (starts[index].lerp(source.position,time).x-starts[target_index].lerp(target.position,time).x)*target.combat.facing > 0
					var defensive: bool = time >= guards[target_index].x and time <= guards[target_index].y and frontal
					contact.merge({"kind":"clash" if target_active else ("block" if defensive else "bind"),"priority":1,"source":index,"target":target_index,"action":source.combat.action_id,"target_action":target.combat.action_id,"frozen_source":SwordMotion.contact_pose(old_poses[index],poses[index],time),"frozen_target":SwordMotion.contact_pose(old_poses[target_index],poses[target_index],time)})
					candidates.append(contact)
			var hit: Dictionary = SwordGeometry.sword_body(starts[index],source.position,old_poses[index],poses[index],starts[target_index],target.position,old_poses[target_index],poses[target_index],window.x,window.y)
			if not hit.is_empty():
				var time: float = hit["time"]
				var target_pose: Dictionary = old_poses[target_index] if time < 0.5 else poses[target_index]
				var context: Dictionary = {"target_position":starts[target_index].lerp(target.position,time),"target_pose":target_pose,"blade":SwordGeometry.at(old_poses[index],poses[index],time),"source_position":starts[index].lerp(source.position,time),"slash":source.combat.slash_angle,"progress":clampf((CombatTuning.KNIFE_ACTIVE-source.combat.remaining-delta*(1-time))/CombatTuning.KNIFE_SWEEP,0,1),"velocity":source.velocity.x}
				candidates.append({"time":time,"priority":3,"kind":"knife","source":index,"target":target_index,"action":source.combat.action_id,"position":hit["position"],"cut_context":context})
	append_bullet_contacts(delta,starts,old_poses,poses,intervals,candidates)
	resolve_candidates(candidates,delta)
	advance_projectiles(delta)
	for index in fired:
		var actor: Fighter = actors[index]
		# The emission is at the slice boundary; an earlier interruption cancels it.
		if actor.combat.phase != "gun_recovery" or actor.combat.health <= 0 or actors[1-index].combat.health <= 0:
			actor.combat.ammo += 1
			actor.combat.shot_cooldown = 0.0
			if actor.combat.health > 0 and actor.combat.phase == "gun_recovery":
				actor.combat.gun_queued = false
				actor.combat.gun_clock = actor.combat.gun_last_fire+CombatTuning.GUN_HOLSTER_START
		else:
			spawn_bullet(index)

func append_bullet_contacts(delta: float,starts: Array[Vector2],old_poses: Array[Dictionary],poses: Array[Dictionary],intervals: Array[Vector2],candidates: Array[Dictionary]) -> void:
	bullet_context = {"delta":delta,"starts":starts,"old":old_poses,"poses":poses,"intervals":intervals}
	for bullet in projectiles:
		append_projectile_contacts(bullet,candidates)

func append_projectile_contacts(bullet: DuelProjectile,candidates: Array[Dictionary],returned: bool = false) -> void:
	var delta: float = bullet_context["delta"]
	var starts: Array[Vector2] = bullet_context["starts"]
	var old_poses: Array[Dictionary] = bullet_context["old"]
	var poses: Array[Dictionary] = bullet_context["poses"]
	var intervals: Array[Vector2] = bullet_context["intervals"]
	var from: float = bullet.slice_from
	# Extrapolated origin keeps actor and projectile sweeps in the same global
	# time coordinate, including the remainder after a reflection mid-slice.
	var motion: Vector2 = bullet.velocity*delta
	var origin: Vector2 = bullet.position-motion*from
	for other in projectiles:
		if other == bullet or bullet.owner == other.owner or (not returned and bullet.id >= other.id): continue
		var begin: float = maxf(from,other.slice_from)
		var other_origin: Vector2 = other.position-other.velocity*delta*other.slice_from
		var relative: Vector2 = origin+motion*begin-other_origin-other.velocity*delta*begin
		var time: float = DuelProjectile.collision_time(relative,(motion-other.velocity*delta)*(1-begin),CombatTuning.BULLET_RADIUS*2)
		if time >= 0: add_contact(candidates,begin+time*(1-begin),0,"cancel",bullet,{"other":other,"other_revision":other.reflections})
	var target_index: int = 1-bullet.owner
	var target: Fighter = actors[target_index]
	var lower: float = maxf(from,intervals[target_index].x)
	if lower <= intervals[target_index].y:
		var margin: float = CombatTuning.BULLET_CUT_MARGIN
		if target.combat.cutting_bullet and absf(actors[0].position.x-actors[1].position.x) > CombatTuning.BULLET_EVADE_LUNGE_RANGE:
			margin = CombatTuning.BULLET_EVADE_CUT_MARGIN
		var time: float = SwordGeometry.bullet_sword(origin,origin+motion,starts[target_index],target.position,old_poses[target_index],poses[target_index],lower,intervals[target_index].y,margin)
		var elapsed: float = SwordMotion.slash_index(target.combat)/CombatTuning.SLASH_FPS-(1-time)*delta
		var blade: Dictionary = SwordGeometry.at(old_poses[target_index],poses[target_index],maxf(0,time))
		add_contact(candidates,time,2,"cut",bullet,{"target":target_index,"elapsed":elapsed,"blade_angle":blade["angle"],"target_x":starts[target_index].lerp(target.position,maxf(0,time)).x})
	if target.combat.health > 0:
		for window in subtract_interval(Vector2(from,1),bullet_evasion_windows[target_index]):
			var time: float = SwordGeometry.bullet_body(origin,origin+motion,starts[target_index],target.position,old_poses[target_index],poses[target_index],window.x,window.y)
			add_contact(candidates,time,4,"bullet_hit",bullet,{"target":target_index})
	var remaining_motion: Vector2 = motion*(1-from)
	var wall_query := PhysicsRayQueryParameters2D.create(bullet.position,origin+motion,1)
	var wall: Dictionary = actors[0].get_world_2d().direct_space_state.intersect_ray(wall_query)
	if not wall.is_empty():
		var time: float = from+bullet.position.distance_to(wall["position"])/maxf(motion.length(),0.000001)
		add_contact(candidates,time,-1,"wall",bullet)
	if remaining_motion.length() >= bullet.remaining_range:
		add_contact(candidates,from+bullet.remaining_range/maxf(motion.length(),0.000001),5,"expired",bullet)

func resolve_candidates(candidates: Array[Dictionary],delta: float) -> void:
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["priority"]) < int(b["priority"]) if absf(float(a["time"]) - float(b["time"])) < 0.000001 else float(a["time"]) < float(b["time"]))
	var current_time: float = -1.0
	var damage: Array[Dictionary] = []
	while not candidates.is_empty():
		var contact: Dictionary = candidates.pop_front()
		if absf(float(contact["time"]) - current_time) > 0.000001:
			apply_damage(damage)
			damage.clear()
			current_time = float(contact["time"])
		resolve_contact(contact, damage, delta)
		# Blade contacts can cancel an evade before a later bullet in this
		# same slice. Restore body contacts from the interruption onward.
		for index in 2:
			var state: CombatState = actors[index].combat
			if bullet_evasion_windows[index].x <= bullet_evasion_windows[index].y and (not state.cutting_bullet or state.phase not in ["knife_startup","knife_active","knife_recovery"]):
				bullet_evasion_windows[index] = Vector2(2,-1)
				if state.health <= 0 or bullet_context.is_empty(): continue
				for bullet in projectiles:
					if bullet.owner == index: continue
					var motion: Vector2 = bullet.velocity*delta
					var origin: Vector2 = bullet.position-motion*bullet.slice_from
					var begin: float = maxf(current_time,bullet.slice_from)
					var time: float = SwordGeometry.bullet_body(origin,origin+motion,bullet_context["starts"][index],actors[index].position,bullet_context["old"][index],bullet_context["poses"][index],begin,1)
					add_contact(return_candidates,time,4,"bullet_hit",bullet,{"target":index})
		if not return_candidates.is_empty():
			candidates.append_array(return_candidates)
			return_candidates.clear()
			candidates.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
				return int(a["priority"]) < int(b["priority"]) if absf(float(a["time"])-float(b["time"])) < 0.000001 else float(a["time"]) < float(b["time"]))
	apply_damage(damage)
	bullet_context.clear()

func advance_projectiles(delta: float) -> void:
	for bullet in projectiles:
		bullet.position += bullet.velocity * delta*(1-bullet.slice_from)
		bullet.remaining_range -= bullet.velocity.length() * delta*(1-bullet.slice_from)
		bullet.slice_from = 0.0
	if actors[0].combat.health <= 0 and actors[1].combat.health <= 0: projectiles.clear()

func pending_projectiles() -> bool:
	# Only projectiles already emitted before a lethal impact may defer score.
	# Range/walls/cutting still resolve normally; new shots are disabled above.
	return not projectiles.is_empty() and (actors[0].combat.health <= 0 or actors[1].combat.health <= 0) and (actors[0].combat.health > 0 or actors[1].combat.health > 0)

static func bullet_evasion_interval(previous: Dictionary,current: Dictionary,delta: float) -> Vector2:
	if int(current["health"]) <= 0 or not bool(current.get("cutting_bullet",false)) or current["phase"] not in ["knife_startup","knife_active","knife_recovery"]:
		return Vector2(2,-1)
	var elapsed: float
	var startup: float = float(current["startup_duration"])
	# Use time since the deliberate evade began, including its preparation.
	# The return/recovery remains vulnerable and does not extend this window.
	if previous["action_id"] != current["action_id"] and current["phase"] == "knife_startup":
		# A new evade may replace an ordinary windup or execute from a buffer.
		# Its predecessor's elapsed preparation never supplies protection.
		elapsed = startup-float(current["remaining"])-delta
	elif previous["phase"] == "knife_active": elapsed = startup+CombatTuning.KNIFE_ACTIVE-float(previous["remaining"])
	elif previous["phase"] == "knife_startup": elapsed = startup-float(previous["remaining"])
	else: return Vector2(2,-1)
	var begin: float = maxf(0,(CombatTuning.BULLET_EVADE_BEGIN-elapsed)/delta)
	var end: float = minf(1,(startup+CombatTuning.BULLET_EVADE_ACTIVE_END-elapsed)/delta-0.000001)
	return Vector2(begin,end)

static func active_interval(previous: Dictionary,current: Dictionary,delta: float) -> Vector2:
	if previous["phase"] == "knife_active": return Vector2(0,minf(1,float(previous["remaining"])/delta))
	if previous["phase"] == "knife_startup" and current["phase"] == "knife_active": return Vector2(clampf(float(previous["remaining"])/delta,0,1),1)
	return Vector2(2,-1)

static func weapon_present(state: CombatState) -> bool:
	return state.health > 0 and not state.phase.begins_with("gun") and state.phase not in ["hurt","dead","reload"] and not state.posture.begins_with("sidestep")

static func guard_interval(previous: Dictionary,current: Dictionary,delta: float) -> Vector2:
	if String(current["posture"]).begins_with("sidestep") or not Dictionary(current["queued_knife"]).is_empty(): return Vector2(2,-1)
	if not Dictionary(previous["queued_knife"]).is_empty() and current["posture"] == "stand" and previous["phase"] == "idle": return Vector2(clampf(float(previous["posture_time"])/delta,0,1),1)
	if int(current["health"]) <= 0: return Vector2(2,-1)
	if previous["action_id"] != current["action_id"]:
		return Vector2(0,1) if current["phase"] == "knife_startup" else Vector2(2,-1)
	if previous["phase"] in ["idle","knife_startup"]:
		return Vector2(0,minf(1,float(previous["remaining"])/delta)) if previous["phase"] == "knife_startup" and current["phase"] != "knife_startup" else Vector2(0,1)
	if current["phase"] == "idle": return Vector2(clampf(float(previous["remaining"])/delta,0,1),1)
	return Vector2(2,-1)

static func duck_interval(previous: Dictionary,current: Dictionary,delta: float) -> Vector2:
	return dodge_interval(previous,current,delta,"crouch",["idle","block_recovery"])

static func sidestep_interval(previous: Dictionary,current: Dictionary,delta: float) -> Vector2:
	if String(previous["phase"]).begins_with("gun") and int(current["health"]) > 0:
		var clock: float = float(previous.get("gun_clock",0))
		var until: float = minf(maxf(float(previous.get("gun_dodge_until",0)),float(current.get("gun_dodge_until",0))),CombatTuning.GUN_DODGE_START+CombatTuning.GUN_DODGE_LIMIT)
		var begin: float = maxf(0,(CombatTuning.GUN_DODGE_START-clock)/delta)
		var end: float = minf(1,(until-clock)/delta-0.000001)
		if begin <= end: return Vector2(begin,end)
	return dodge_interval(previous,current,delta,"sidestep",["idle"])

static func dodge_interval(previous: Dictionary,current: Dictionary,delta: float,kind: String,phases: Array[String]) -> Vector2:
	# Native Collision_0 checks state=dodge and dodgetype, not a separate
	# vulnerable entry timer. Return keeps the type until the rise completes.
	if int(current["health"]) <= 0: return Vector2(2,-1)
	if String(current["posture"]).begins_with(kind) and current["phase"] in phases: return Vector2(0,1)
	if previous["posture"] == kind+"_exit" and current["posture"] == "stand" and previous["phase"] in phases:
		return Vector2(0,clampf(float(previous["posture_time"])/delta-0.000001,0,1))
	return Vector2(2,-1)

static func subtract_interval(window: Vector2,excluded: Vector2) -> Array[Vector2]:
	if window.x > window.y: return []
	if excluded.x > excluded.y or excluded.x > window.y or excluded.y < window.x: return [window]
	var result: Array[Vector2] = []
	if window.x < excluded.x: result.append(Vector2(window.x,minf(window.y,excluded.x-0.000001)))
	if excluded.y < window.y: result.append(Vector2(maxf(window.x,excluded.y+0.000001),window.y))
	return result

func add_contact(list: Array[Dictionary], time: float, priority: int, kind: String, bullet: DuelProjectile, extra: Dictionary = {}) -> void:
	if time < 0 or time > 1:
		return
	var contact: Dictionary = {"time": time, "priority": priority, "kind": kind, "bullet": bullet,"revision":bullet.reflections}
	contact.merge(extra)
	list.append(contact)

func resolve_contact(contact: Dictionary, damage: Array[Dictionary], delta: float) -> void:
	var kind: String = contact["kind"]
	if kind in ["knife","block","clash","bind"]:
		var index: int = contact["source"]
		var target_index: int = contact["target"]
		var source: Fighter = actors[index]
		var target: Fighter = actors[target_index]
		if source.combat.health <= 0 or target.combat.health <= 0 or not source.combat.phase.begins_with("knife") or source.combat.action_id != int(contact["action"]) or source.combat.hit_targets.has(target_index): return
		if kind != "knife" and (target.combat.action_id != int(contact["target_action"]) or target.combat.phase in ["hurt","dead"]): return
		source.combat.record_knife_contact(target_index)
		if kind == "knife":
			damage.append({"kind":"knife","source":index,"target":target_index,"position":contact["position"],"cut_context":contact["cut_context"],"time":contact["time"]})
		elif kind == "block":
			source.combat.blade_angle = float(contact["a_angle"])
			target.combat.blade_angle = float(contact["b_angle"])
			target.combat.block_contact(CombatTuning.SWORD_HITSTOP)
			source.combat.stun(CombatTuning.BLOCK_STUN,CombatTuning.SWORD_HITSTOP)
			push_actor(index, -source.combat.facing * CombatTuning.BLOCK_PUSH)
			source.combat.mark_contact("block",false)
			target.combat.mark_contact("block",true)
			emit_effect("knife",index,target_index,"block",contact["position"],{"angle":float(contact["a_angle"])})
		else:
			# Recovery/back-facing contact still has volume, but is not a guard:
			# no counter reward or long defensive stun.
			source.combat.blade_angle = float(contact["a_angle"])
			target.combat.blade_angle = float(contact["b_angle"])
			source.combat.clash_contact(contact["frozen_source"])
			if target.combat.phase.begins_with("knife"):
				target.combat.record_knife_contact(index)
				target.combat.clash_contact(contact["frozen_target"])
			else: target.combat.stun(CombatTuning.CLASH_STUN,CombatTuning.SWORD_HITSTOP)
			source.combat.mark_contact(kind,false)
			target.combat.mark_contact(kind,true)
			emit_effect("knife",index,target_index,kind,contact["position"],{"angle":float(contact["a_angle"])})
		return
	var bullet: DuelProjectile = contact["bullet"]
	if not projectiles.has(bullet) or int(contact.get("revision",0)) != bullet.reflections:
		return
	var point: Vector2 = bullet.position + bullet.velocity * delta * (float(contact["time"])-bullet.slice_from)
	match kind:
		"cancel":
			var other: DuelProjectile = contact["other"]
			if not projectiles.has(other) or int(contact.get("other_revision",0)) != other.reflections: return
			projectiles.erase(other)
			projectiles.erase(bullet)
			emit_effect("gun", bullet.owner, other.owner, "cancel", point)
		"cut":
			var target_index: int = contact["target"]
			var state: CombatState = actors[target_index].combat
			if not state.phase.begins_with("knife") or state.health <= 0: return
			var elapsed: float = float(contact.get("elapsed",-1))
			var frontal: bool = bullet.velocity.x*state.facing < 0 and (point.x-float(contact.get("target_x",actors[target_index].position.x)))*state.facing >= 0
			if bullet.reflections == 0 and frontal and elapsed >= CombatTuning.BULLET_PARRY_BEGIN and elapsed < CombatTuning.BULLET_PARRY_BEGIN+CombatTuning.BULLET_PARRY_WINDOW:
				var incoming: Vector2 = bullet.velocity
				var previous_owner: int = bullet.owner
				bullet.remaining_range -= incoming.length()*delta*(float(contact["time"])-bullet.slice_from)
				bullet.position = point
				bullet.slice_from = float(contact["time"])
				bullet.velocity = (-incoming).rotated(sin(float(contact.get("blade_angle",0)))*0.12)
				bullet.owner = target_index
				bullet.reflections += 1
				emit_effect("gun",previous_owner,target_index,"reflect",point,{"outgoing":bullet.velocity,"incoming":incoming})
				if not bullet_context.is_empty(): append_projectile_contacts(bullet,return_candidates,true)
			else:
				projectiles.erase(bullet)
				emit_effect("gun",bullet.owner,target_index,"cut",point,{"incoming":bullet.velocity})
		"bullet_hit":
			projectiles.erase(bullet)
			damage.append({"kind":"gun","source":bullet.owner,"target":contact["target"],"position":point,"velocity":bullet.velocity,"time":contact["time"]})
		_:
			projectiles.erase(bullet)

func rollback_pending_load(index: int, impact_time: float) -> void:
	# advance() reaches the slice end before ordered impacts are resolved.
	# A hit or round end earlier than this slice's loading milestone cannot grant ammo.
	var state: CombatState = actors[index].combat
	var before: Dictionary = reload_context.get(index,{})
	if before.is_empty() or not state.reload_loaded or float(before["clock"]) >= CombatTuning.RELOAD_LOAD_TIME-0.000001: return
	var clock: float = float(before["clock"])+float(before["delta"])*impact_time
	if clock < CombatTuning.RELOAD_LOAD_TIME-0.000001:
		state.ammo = int(before["ammo"])
		state.reload_loaded = false

func apply_damage(contacts: Array[Dictionary]) -> void:
	# Defense was already resolved. Apply the same-time batch without consulting
	# the attacker's now-changed phase, allowing genuine simultaneous lethal hits.
	var simultaneous: Dictionary = {}
	var lethal_time: float = INF
	for contact in contacts:
		if contact["kind"] == "gun" and actors[int(contact["target"])].combat.health == CombatTuning.GUN_DAMAGE:
			simultaneous[int(contact["target"])] = true
	for contact in contacts:
		var target: Fighter = actors[int(contact["target"])]
		if target.combat.health <= 0: continue
		rollback_pending_load(int(contact["target"]),float(contact.get("time",1.0)))
		var knife: Dictionary = {}
		if contact["kind"] == "knife" and contact.has("cut_context"):
			var context: Dictionary = contact["cut_context"]
			knife = CutDamage.describe(contact["position"],context["target_position"],context["target_pose"],context["blade"],context["source_position"],context["slash"],context["progress"],context["velocity"])
		var amount: int = CombatTuning.KNIFE_DAMAGE if contact["kind"] == "knife" else CombatTuning.GUN_DAMAGE
		var spec: Dictionary = {}
		if target.combat.health <= amount:
			var direction: Vector2 = contact.get("velocity",Vector2(actors[int(contact["source"])].combat.facing,0))
			spec = DeathAnimation.describe(contact["kind"],contact.get("position",target.position+Vector2(0,-40)),target,direction,knife)
			if contact["kind"] == "gun":
				var other: Fighter = actors[int(contact["source"])]
				if simultaneous.size() == 2:
					DeathAnimation.pair(spec,"D01",int(contact["target"]) == 1)
				elif other.combat.health <= 0 and other.combat.death_visual.get("cause","") == "gun":
					DeathAnimation.pair(spec,"D02",true)
					other.combat.death_visual["duel_id"] = "D02"
			target.combat.death_visual = spec
			target.corpse.create(target.combat.death_visual)
		target.combat.health = maxi(0,target.combat.health-amount)
		target.combat.phase = "dead" if target.combat.health == 0 else "hurt"
		target.combat.remaining = 0.0 if target.combat.health == 0 else 0.20
		target.combat.counter_remaining = 0.0
		target.combat.hitstop_remaining = 0.0
		target.combat.cancel_posture()
		target.combat.clear_reload()
		target.combat.clear_gun()
		target.combat.clear_contact()
		if target.combat.health == 0: lethal_time = minf(lethal_time,float(contact.get("time",1.0)))
		target.combat.recoil_step = 0.0
		target.combat.view_clock = 0
		target.flash_remaining = 0.12
		emit_effect(contact["kind"], contact["source"], contact["target"], "hit", contact.get("position",target.position + Vector2(0, -28)),{"death_visual":spec,"wound":target.corpse.wound.duplicate(true),"velocity":contact.get("velocity",Vector2.ZERO)})
	if is_finite(lethal_time):
		for index in actors.size():
			if actors[index].combat.health <= 0: continue
			rollback_pending_load(index,lethal_time)
			actors[index].combat.cancel_reload()

func spawn_bullet(owner: int) -> DuelProjectile:
	projectile_serial += 1
	var bullet := DuelProjectile.new()
	bullet.id = projectile_serial
	bullet.round_id = round_id
	bullet.owner = owner
	var state: CombatState = actors[owner].combat
	var spread: int = maxi(0,state.gun_shots-1)*CombatTuning.GUN_SPREAD_STEP_DEG
	state.gun_angle = deg_to_rad(float(spread_rng.randi_range(1,spread)*(1 if spread_rng.randf() < 0.5 else -1))) if spread > 0 else 0.0
	bullet.position = actors[owner].position+GunMotion.muzzle(state)
	bullet.velocity = Vector2(cos(state.gun_angle)*state.facing,sin(state.gun_angle))*CombatTuning.BULLET_SPEED
	projectiles.append(bullet)
	emit_effect("gun", owner, -1, "fire", bullet.position,{"angle":state.gun_angle,"shot":state.gun_shots,"facing":state.facing})
	return bullet

func emit_effect(kind: String, source: int, target: int, result: String, point: Vector2, details: Dictionary = {}) -> void:
	event_serial += 1
	var data: Dictionary = {"round": round_id, "event": event_serial, "kind": kind, "source": source, "target": target, "result": result, "position": point}
	data.merge(details)
	effect.emit(data)

func separate_actors() -> void:
	if actors[1].position.x - actors[0].position.x < CombatTuning.BODY_GAP:
		var half: float = CombatTuning.BODY_GAP/2
		var center: float = clampf((actors[0].position.x + actors[1].position.x) / 2,CombatTuning.LEFT_LIMIT+half,CombatTuning.RIGHT_LIMIT-half)
		actors[0].position.x = center-half
		actors[1].position.x = center+half

func push_actor(index: int, offset: float) -> void:
	var lower: float = CombatTuning.LEFT_LIMIT if index == 0 else actors[0].position.x+CombatTuning.BODY_GAP
	var upper: float = actors[1].position.x-CombatTuning.BODY_GAP if index == 0 else CombatTuning.RIGHT_LIMIT
	actors[index].position.x = clampf(actors[index].position.x + offset, lower, upper)
	actors[index].velocity.x = 0.0

func reset(next_round: int = 1) -> void:
	round_id = next_round
	event_serial = 0
	projectiles.clear()
	actors[0].reset_actor(160, 1)
	actors[1].reset_actor(480, -1)

func projectile_snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for bullet in projectiles:
		result.append(bullet.snapshot())
	return result

func apply_projectiles(data: Array) -> void:
	projectiles.clear()
	for item in data:
		if int(item["round"]) == round_id:
			projectiles.append(DuelProjectile.from_snapshot(item))
