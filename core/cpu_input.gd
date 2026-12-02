class_name CpuInput
extends RefCounted

var difficulty: int = 1
var profile: Dictionary = CpuDifficulty.profile(1)
var reaction_left: float = CombatTuning.AI_REACTION
var held: Dictionary = {"move": 0.0, "aim": 0.0, "slash":0.0}
var allow_gun: bool = false
var rng := RandomNumberGenerator.new()
var dodged_action: int = -1
var attack_wait: float = 1.4
var guard_wait: float = 0.0
var defended_action: int = -1
var defense_choice: float = 0.0
var counter_latched: bool = false
var last_cut_family: String = ""
var tactic: String = "observe"
var observed_action: int = -1
var punished_action: int = -1
var last_target_phase: String = "idle"
var feint_wait: float = 0.0
var cut_memory: Array[float] = [1.0,1.0,1.0]
var pressure_distance: float = 78.0
var last_own_phase: String = "idle"
var gun_repeat_shot: int = -1
var gun_repeat_action: int = -1
var bullet_observed: Dictionary = {}
var bullet_scan_left: float = 0.0
var bullet_waiting: bool = false
var bullet_cut_id: int = -1
var bullet_cut_action: int = -1
const COMFORT_NEAR: float = 94.0
const COMFORT_FAR: float = 118.0

func set_difficulty(value: int) -> void:
	difficulty = CpuDifficulty.valid_level(value)
	profile = CpuDifficulty.profile(difficulty)
	cut_memory = [1.0,1.0,1.0]
	reset_round()

func reset_round() -> void:
	reaction_left = float(profile["reaction"])
	held = {"move":0.0,"aim":0.0,"slash":0.0}
	attack_wait = float(profile["initial_wait"]); guard_wait = 0.0; feint_wait = 0.0
	defended_action = -1; dodged_action = -1; observed_action = -1; punished_action = -1
	counter_latched = false; last_target_phase = "idle"; last_own_phase = "idle"
	pressure_distance = 78.0; tactic = "observe"
	gun_repeat_shot = -1; gun_repeat_action = -1
	bullet_observed.clear(); bullet_scan_left = 0.0; bullet_waiting = false
	bullet_cut_id = -1
	bullet_cut_action = -1

func command(delta: float, actor: Fighter, target: Fighter, bullets: Array[DuelProjectile] = []) -> Dictionary:
	attack_wait = maxf(0,attack_wait-delta)
	guard_wait = maxf(0,guard_wait-delta)
	feint_wait = maxf(0,feint_wait-delta)
	if actor.combat.counter_remaining <= 0: counter_latched = false
	if actor.combat.health <= 0:
		held = {"move":0.0,"aim":held["aim"],"slash":held["slash"]}
		return held.duplicate()
	reaction_left -= delta
	var defense: Dictionary = bullet_defense(delta,actor,bullets,target)
	if not defense.is_empty():
		held = {"move":defense["move"],"aim":defense["aim"],"slash":defense["slash"]}
		if bool(defense.get("knife",false)):
			attack_wait = rng.randf_range(profile["attack_min"],profile["attack_max"])
			last_cut_family = SwordMotion.source_family(float(defense["slash"]))
		return defense
	if target.combat.health <= 0:
		held = {"move":0.0,"aim":held["aim"],"slash":held["slash"]}
		return held.duplicate()
	if reaction_left > 0: return held.duplicate()
	reaction_left = float(profile["reaction"])
	var distance: float = absf(target.position.x-actor.position.x)
	var direction: float = signf(target.position.x-actor.position.x)
	var result: Dictionary = {"move":0.0,"aim":held["aim"],"slash":held["slash"]}
	var ready: bool = actor.combat.can_release_knife()
	var committed: bool = target.combat.phase in ["knife_startup","knife_active"]
	var closing: bool = (target.velocity.x-actor.velocity.x)*direction < -20 and distance <= 108
	# A successful crouch/sidestep removes the current geometric contact; it
	# does not mean the already-observed committed cut has finished.
	var holding_cut: bool = bool(held.get("defense_hold",false)) and defended_action == target.combat.action_id
	var threat: bool = committed and distance <= 126 and (holding_cut or cut_can_reach(target,actor,target.combat.slash_angle) or closing)
	if actor.combat.phase == "stunned" and last_own_phase.begins_with("knife"): pressure_distance = 54.0 if pressure_distance > 65 else 82.0
	last_own_phase = actor.combat.phase
	# Learn released actions only. A moving ready sword is not evidence of
	# an incoming cut and must not spend a dodge or a backstep.
	if committed and observed_action != target.combat.action_id:
		observed_action = target.combat.action_id
		var family: int = CombatTuning.cut_family(target.combat.slash_angle)
		for index in 3: cut_memory[index] *= float(profile.get("memory_decay",0.85))
		cut_memory[family] += 1.0
	if last_target_phase == "knife_startup" and target.combat.phase == "idle": feint_wait = 0.35
	last_target_phase = target.combat.phase
	var winning_cut: bool = false
	if threat and actor.combat.phase in ["knife_startup","knife_active"]:
		var own_delay: float = (actor.combat.remaining if actor.combat.phase == "knife_startup" else 0.0)+hit_delay(actor,target,actor.combat.slash_angle)
		var enemy_delay: float = (target.combat.remaining if target.combat.phase == "knife_startup" else 0.0)+hit_delay(target,actor,target.combat.slash_angle)
		winning_cut = own_delay+0.025 < enemy_delay
	var planting_feet: bool = actor.combat.step_remaining > 0 or not actor.combat.queued_knife.is_empty()
	var counter_ready: bool = actor.combat.counter_remaining > 0 and ready and not counter_latched
	var tactical: Dictionary = {}
	if bool(profile.get("advanced_tactics",false)) and not planting_feet and not counter_ready and not threat and ready and actor.combat.posture == "stand":
		tactical = advanced_tactics(actor,target,distance,direction)
	if planting_feet:
		tactic = "plant_feet"
	elif winning_cut:
		# Do not abandon an earlier committed hit just because the opponent
		# raised/released late. Timing is estimated from the visible actions.
		tactic = "finish_cut"
	elif threat and (actor.combat.posture == "stand" or bool(held.get("defense_hold",false))):
		tactic = "defend"
		result["aim"] = intercept_guard(actor,target)
		# Guard and give ground early; commit evasion near the live swing.
		# A canceled preparation cannot drain the same defense repeatedly.
		var imminent: bool = target.combat.phase == "knife_active" or target.combat.remaining <= float(profile["defense_commit"])
		if defended_action == target.combat.action_id and bool(held.get("defense_hold",false)):
			result["defense_hold"] = true
		if defended_action != target.combat.action_id and imminent:
			defended_action = target.combat.action_id
			defense_choice = rng.randf()
			if actor.combat.phase == "idle" and actor.combat.step_cooldown <= 0 and retreat_axis(actor,direction) != 0 and defense_choice < float(profile["step_chance"]):
				result["step"] = -direction
			elif actor.combat.phase in ["idle","knife_startup"] and defense_choice < float(profile["defense_chance"]):
				result["defense_hold"] = true; dodged_action = target.combat.action_id
		if not result.has("step") and not result.get("defense_hold",false) and distance < COMFORT_NEAR:
			result["move"] = retreat_axis(actor,direction)
	elif counter_ready:
		# A earned block counter has its own one-shot opportunity. The ordinary
		# attack interval must not erase it before the defensive recovery ends.
		var slash: float = counter_cut(actor,target) if bool(profile.get("advanced_tactics",false)) else choose_cut(target)
		if is_finite(slash) and cut_can_reach(actor,target,slash):
			result["slash"] = slash; result["knife"] = true
			counter_latched = true
			tactic = "counter"
		else:
			result["move"] = direction if distance > 72 else retreat_axis(actor,direction)
			tactic = "counter_distance"
	elif actor.combat.posture != "stand":
		tactic = "dodge_return"
		if ready and not actor.combat.posture.ends_with("enter") and target.combat.phase in ["knife_recovery","stunned"]:
			var slash: float = punish_cut(actor,target,true)
			if is_finite(slash): result["slash"] = slash; result["knife"] = true
	elif not tactical.is_empty():
		result.merge(tactical,true)
	elif ready and target.combat.phase.begins_with("gun") and distance >= 65 and distance <= CombatTuning.GUN_RANGE+40:
		# The visible draw is enough to stop walking into the muzzle. Only an
		# observed projectile can select and release the actual cutting action.
		result["aim"] = 0.0
		tactic = "watch_gun"
	elif allow_gun and actor.combat.can_repeat_gun() and (gun_repeat_action != actor.combat.action_id or gun_repeat_shot != actor.combat.gun_shots):
		gun_repeat_action = actor.combat.action_id
		gun_repeat_shot = actor.combat.gun_shots
		# Same finite ammo/click buffer as a human. Prefer short bursts; don't
		# renew a close-range gun stance against a committed middle cut.
		if distance >= 65 and distance <= CombatTuning.GUN_RANGE and not (committed and CombatTuning.cut_family(target.combat.slash_angle) == 1) and (not bool(profile.get("advanced_tactics",false)) or gun_window(actor,target,distance,true)) and rng.randf() < float(profile["burst_early"] if actor.combat.gun_shots < 3 else profile["burst_late"]):
			result["gun"] = true
			tactic = "gun_repeat"
		else: tactic = "gun_holster"
	elif allow_gun and actor.combat.can_reload() and actor.combat.ammo==0 and distance>=COMFORT_FAR and not committed:
		result["reload"] = true
		tactic = "reload"
	elif actor.combat.phase=="reload":
		result["move"] = retreat_axis(actor,direction) if distance<COMFORT_FAR else 0.0
		tactic = "reload_space"
	elif ready and target.combat.phase == "reload" and bool(profile["chase_reload"]):
		tactic = "punish_reload"
		var slash: float = open_cut(actor,target)
		if is_finite(slash):
			result["slash"] = slash; result["knife"] = true
		else: result["move"] = direction
	elif not ready:
		tactic = "recover"
		if bool(profile.get("advanced_tactics",false)) and actor.combat.phase == "knife_recovery" and distance < COMFORT_NEAR:
			result["move"] = retreat_axis(actor,direction)
	elif target.combat.phase in ["knife_recovery","stunned"] and ready and target.combat.action_id != punished_action:
		tactic = "punish"
		var slash: float = punish_cut(actor,target)
		if is_finite(slash):
			result["slash"] = slash; result["knife"] = true
			punished_action = target.combat.action_id
		else:
			tactic = "hold_guard"
			result["move"] = retreat_axis(actor,direction) if distance < COMFORT_NEAR else 0.0
	elif allow_gun and ready and actor.combat.ammo > 0 and distance >= COMFORT_NEAR and distance <= CombatTuning.GUN_RANGE and (not bool(profile.get("advanced_tactics",false)) or gun_window(actor,target,distance)) and rng.randf() < float(profile["gun_chance"]):
		result["gun"] = true
		tactic = "gun"
	else:
		tactic = "space"
		if guard_wait <= 0 and actor.combat.can_adjust_pose():
			result["aim"] = ready_guard(actor,target)
			guard_wait = rng.randf_range(profile["guard_min"],profile["guard_max"])
		if distance < (44 if attack_wait <= 0 and ready else 65):
			result["move"] = retreat_axis(actor,direction)
		elif attack_wait > 0 or not ready or feint_wait > 0:
			if distance > COMFORT_FAR: result["move"] = direction
			elif distance < COMFORT_NEAR: result["move"] = retreat_axis(actor,direction)
		else:
			var slash: float = open_cut(actor,target)
			if is_finite(slash) and distance <= pressure_distance+6 and rng.randf() < float(profile["pressure_chance"]):
				result["slash"] = slash; result["knife"] = true
				tactic = "pressure"
			else:
				result["move"] = direction if distance > pressure_distance else 0.0
				if distance <= pressure_distance:
					attack_wait = rng.randf_range(0.25,0.45)
					if not is_finite(slash): pressure_distance = 54.0 if pressure_distance > 65 else 82.0
	if bool(result.get("knife",false)):
		attack_wait = rng.randf_range(profile["attack_min"],profile["attack_max"])
		last_cut_family = SwordMotion.source_family(float(result["slash"]))
	if result.get("knife",false) or result.get("dodge",false) or result.has("step"): result["move"] = 0.0
	held = {"move":result["move"],"aim":result["aim"],"slash":result["slash"]}
	if result.get("defense_hold",false): held["defense_hold"] = true
	return result

func advanced_tactics(actor: Fighter,target: Fighter,distance: float,direction: float) -> Dictionary:
	# Only visible, already-executed state. Returned actions still pass through
	# the same finite ammo, startup, recovery and movement rules as a human.
	if target.combat.phase == "reload":
		var arrival: float = CombatTuning.GUN_STARTUP+distance/CombatTuning.BULLET_SPEED
		if allow_gun and actor.combat.ammo > 0 and distance >= COMFORT_NEAR and distance <= CombatTuning.GUN_RANGE and arrival < target.combat.remaining:
			tactic = "shoot_reload"
			return {"gun":true}
		var slash: float = punish_cut(actor,target)
		if is_finite(slash):
			tactic = "cut_reload"
			return {"knife":true,"slash":slash}
		var travel: float = maxf(0,distance-70)/CombatTuning.WALK_SPEED
		tactic = "chase_reload" if travel+0.25 < target.combat.remaining else "reload_ending"
		return {"move":direction if tactic == "chase_reload" else 0.0}
	if target.combat.phase.begins_with("gun") and target.combat.ammo == 0:
		if distance < COMFORT_NEAR and not target.combat.gun_sidestep():
			var slash: float = open_cut(actor,target)
			if is_finite(slash):
				tactic = "cut_empty_gun"
				return {"knife":true,"slash":slash}
		if allow_gun and actor.combat.ammo > 0 and distance >= COMFORT_FAR and distance <= CombatTuning.GUN_RANGE and gun_window(actor,target,distance):
			tactic = "shoot_empty_gun"
			return {"gun":true}
	var reload_space: float = COMFORT_NEAR+CombatTuning.RELOAD_DURATION*CombatTuning.WALK_SPEED
	if allow_gun and actor.combat.ammo <= 2 and actor.combat.can_reload() and distance >= reload_space and target.combat.ammo == 0 and target.combat.phase == "idle":
		tactic = "safe_reload"
		return {"reload":true}
	return {}

func gun_window(actor: Fighter,target: Fighter,distance: float,repeating: bool = false) -> bool:
	# A nearby opponent can cut the projectile and lunge into our long gun
	# recovery. Keep space for the whole stance unless a visible reload lasts
	# beyond arrival; extending a burst must earn that window again.
	var launch: float = maxf(0,CombatTuning.GUN_REPEAT_INTERVAL-(actor.combat.gun_clock-actor.combat.gun_last_fire)) if repeating else CombatTuning.GUN_STARTUP
	if target.combat.phase == "reload" and launch+distance/CombatTuning.BULLET_SPEED < target.combat.remaining: return true
	return distance >= CombatTuning.BULLET_EVADE_LUNGE_RANGE+CombatTuning.WALK_SPEED*(launch+CombatTuning.GUN_RECOVERY)

func counter_cut(actor: Fighter,target: Fighter) -> float:
	var best: float = INF; var selected: float = INF
	for slash in [-PI/2,0.0,PI/2]:
		var delay: float = hit_delay(actor,target,slash)
		if not is_finite(delay): continue
		var state := CombatState.new(); state.apply_snapshot(actor.combat.snapshot())
		# Advance the real queued release: hitstop / block recovery may use up
		# the shortened counter window, and the held guard affects preparation.
		for frame in 60:
			state.advance(1.0/60,{"knife":true,"slash":slash,"aim":held["aim"]} if frame == 0 else {})
			if state.phase in ["knife_startup","knife_active"]:
				var score: float = float(frame+1)/60+state.remaining+delay
				if score < best: best = score; selected = slash
				break
	return selected

func bullet_defense(delta: float,actor: Fighter,bullets: Array[DuelProjectile],target: Fighter = null) -> Dictionary:
	# Observe only emitted projectiles. Never read the shooter's pending input,
	# random generator or future spread. Keep melee reaction cadence unchanged.
	var visible: Dictionary = {}
	var own_index: int = 0 if actor.name == "Blue" else 1
	for bullet in bullets:
		if bullet.owner != own_index:
			visible[bullet.id] = float(bullet_observed.get(bullet.id,-delta))+delta
	bullet_observed = visible
	bullet_scan_left -= delta
	if actor.combat.action_id == bullet_cut_action and actor.combat.phase in ["knife_active","knife_recovery"] and bullet_cut_id >= 0 and not visible.has(bullet_cut_id):
		# The defended projectile is gone. Use the remaining ordinary swing /
		# return movement to make room for another cut instead of freezing.
		tactic = "bullet_cut_return"; bullet_waiting = false
		return {"move":retreat_axis(actor,float(actor.combat.facing)),"aim":held["aim"],"slash":held["slash"]}
	if (not actor.combat.can_start_knife() and actor.combat.phase != "knife_recovery") or actor.combat.posture != "stand" or actor.combat.step_remaining > 0 or actor.combat.hitstop_remaining > 0:
		bullet_waiting = false
		return {}
	if bullet_scan_left > 0.000001:
		return {"move":held["move"],"aim":held["aim"],"slash":held["slash"]} if bullet_waiting and not visible.is_empty() else {}
	bullet_scan_left = float(profile["bullet_scan"])
	bullet_waiting = false
	var incoming: DuelProjectile
	var impact: float = INF
	var pose: Dictionary = SwordMotion.sample(actor.combat)
	for bullet in bullets:
		if float(visible.get(bullet.id,-1)) < float(profile["bullet_reaction"])-0.000001: continue
		var gap: float = (bullet.position.x-actor.position.x)*actor.combat.facing
		if gap <= 0 or bullet.velocity.x*actor.combat.facing >= -0.001: continue
		var speed: float = bullet.velocity.length()
		var horizon: float = minf(CombatTuning.AI_BULLET_LOOKAHEAD,bullet.remaining_range/maxf(speed,0.001))
		if horizon <= 0: continue
		var end: Vector2 = bullet.position+bullet.velocity*horizon
		if SwordGeometry.body_distance(bullet.position,end,actor.position,pose,CombatTuning.BULLET_RADIUS) > CombatTuning.BULLET_RADIUS: continue
		# Conservative arrival at the front of the body, before its center.
		var arrival: float = maxf(0,(gap-20)/absf(bullet.velocity.x))
		if arrival < impact: incoming = bullet; impact = arrival
	if incoming == null: return {}
	var plan: Dictionary = plan_bullet_cut(actor,incoming,impact,target) if actor.combat.can_start_knife() else {}
	if plan.is_empty():
		# Neither a real cut nor the shared evade window can cover this arrival.
		# Give ground without canceling recovery or granting protection.
		bullet_waiting = true; tactic = "bullet_spacing"
		return {"move":retreat_axis(actor,float(actor.combat.facing)),"aim":held["aim"],"slash":held["slash"]}
	bullet_waiting = true
	tactic = "prepare_bullet_cut"
	var result: Dictionary = {"move":0.0,"aim":held["aim"],"slash":float(plan["slash"])}
	if float(plan["wait"]) <= 0.000001:
		result["knife"] = true
		result["dodge"] = true
		result["bullet_dodge"] = true
		bullet_cut_id = incoming.id
		bullet_cut_action = actor.combat.action_id+1
		bullet_waiting = false
		tactic = "cut_bullet"
	return result

func forecast_clock(state: CombatState) -> Dictionary:
	# Only the inputs read by the shared active/evasion interval functions.
	# Avoid copying network, cosmetic and queued-input dictionaries per frame.
	return {"health":state.health,"cutting_bullet":state.cutting_bullet,"phase":state.phase,
		"startup_duration":state.startup_duration,"remaining":state.remaining,"action_id":state.action_id}

func plan_bullet_cut(actor: Fighter,bullet: DuelProjectile,impact: float,target: Fighter = null) -> Dictionary:
	var best: Dictionary = {}
	var evade: Dictionary = {}
	var best_return: float = INF
	var evade_return: float = INF
	var dt: float = 1.0/60.0
	var lifetime: float = bullet.remaining_range/maxf(bullet.velocity.length(),0.001)
	var close: bool = target != null and target.combat.health > 0 and absf(target.position.x-actor.position.x) <= CombatTuning.BULLET_EVADE_LUNGE_RANGE
	for slash in [0.0,-PI/2,PI/2]:
		var probe := CombatState.new()
		probe.apply_snapshot(actor.combat.snapshot())
		var blocked: Array[bool] = []
		var dodged: Array[bool] = []
		var initial: Dictionary = SwordMotion.sample(probe)
		for slot in 19:
			var wait: float = float(slot)/30.0
			blocked.append(wait >= impact or SwordGeometry.body_distance(bullet.position,bullet.position+bullet.velocity*wait,actor.position,initial,CombatTuning.BULLET_RADIUS) <= CombatTuning.BULLET_RADIUS)
			dodged.append(false)
		var open_slots: int = blocked.count(false)
		var elapsed: float = 0.0
		var position: Vector2 = actor.position
		var velocity: float = actor.velocity.x
		# Forecast the same explicit evade and host-owned distance branch as a
		# human. Opponent movement/inputs remain unknown; live simulation decides.
		for frame in 60:
			# All later ages are elapsed + a nonnegative wait. Once the
			# projectile expires or every slot is closed, no plan can change.
			if elapsed >= lifetime or open_slots == 0: break
			if frame > 0 and probe.startup_duration+CombatTuning.KNIFE_ACTIVE+CombatTuning.knife_recovery(slash) >= best_return: break
			var previous: Dictionary = forecast_clock(probe)
			var before: Dictionary = SwordMotion.sample(probe)
			probe.advance(dt,{"dodge":true,"bullet_dodge":true,"bullet_dodge_lunge":close,"slash":slash,"aim":held["aim"]} if frame == 0 else {})
			var after: Dictionary = SwordMotion.sample(probe)
			var start_position: Vector2 = position
			velocity = move_toward(velocity,0.0,CombatTuning.MOVE_BRAKE*dt)
			if probe.step_motion_time > 0:
				velocity = probe.step_axis*CombatTuning.STEP_DISTANCE/CombatTuning.STEP_DURATION*probe.step_motion_time/dt
			position.x = clampf(position.x+velocity*dt,CombatTuning.LEFT_LIMIT,CombatTuning.RIGHT_LIMIT)
			if target != null and absf(target.position.x-position.x) < CombatTuning.BODY_GAP:
				position.x = (position.x+target.position.x)/2-probe.facing*CombatTuning.BODY_GAP/2
			var current: Dictionary = forecast_clock(probe)
			var interval: Vector2 = DuelSimulation.active_interval(previous,current,dt)
			var evasion: Vector2 = DuelSimulation.bullet_evasion_interval(previous,current,dt)
			var exposed: Array[Vector2] = DuelSimulation.subtract_interval(Vector2(0,1),evasion)
			var body_bounds := Rect2(start_position,Vector2.ZERO)
			for point in SwordGeometry.body(start_position,before): body_bounds = body_bounds.expand(point)
			for point in SwordGeometry.body(position,after): body_bounds = body_bounds.expand(point)
			var a: Array[Vector2] = SwordGeometry.points(start_position,before)
			var b: Array[Vector2] = SwordGeometry.points(position,after)
			var margin: float = CombatTuning.BULLET_CUT_MARGIN if close else CombatTuning.BULLET_EVADE_CUT_MARGIN
			var bounds := Rect2(a[0],Vector2.ZERO).expand(a[1]).expand(b[0]).expand(b[1]).grow(CombatTuning.BULLET_RADIUS+margin+float(after["radius"])+2)
			for slot in 19:
				var wait: float = float(slot)/30.0
				var age: float = elapsed+wait
				if age >= lifetime: break
				if wait+probe.startup_duration+CombatTuning.KNIFE_ACTIVE+CombatTuning.knife_recovery(slash) >= best_return: break
				if blocked[slot]: continue
				var start: Vector2 = bullet.position+bullet.velocity*age
				var end: Vector2 = start+bullet.velocity*dt
				var travel := Rect2(start,Vector2.ZERO).expand(end).grow(CombatTuning.BULLET_RADIUS)
				var body_time: float = INF
				if body_bounds.intersects(travel,true):
					for window in exposed:
						body_time = minf(body_time,SwordGeometry.bullet_body(start,end,start_position,position,before,after,window.x,window.y))
					if evasion.x <= evasion.y and is_finite(SwordGeometry.bullet_body(start,end,start_position,position,before,after,evasion.x,evasion.y)):
						dodged[slot] = true
				var cut_time: float = INF
				if interval.x <= interval.y and bounds.intersects(travel,true):
					cut_time = SwordGeometry.bullet_sword(start,end,start_position,position,before,after,interval.x,interval.y,margin)
				if is_finite(cut_time) and cut_time <= body_time and age+cut_time*dt < lifetime:
					var ready_at: float = wait+probe.startup_duration+CombatTuning.KNIFE_ACTIVE+CombatTuning.knife_recovery(slash)+(age+cut_time*dt)*0.1
					if ready_at < best_return:
						best_return = ready_at
						best = {"slash":slash,"wait":wait}
					blocked[slot] = true
					open_slots -= 1
				elif is_finite(body_time):
					blocked[slot] = true
					open_slots -= 1
				elif dodged[slot] and (end.x-position.x)*probe.facing < -40:
					var ready_at: float = wait+probe.startup_duration+CombatTuning.KNIFE_ACTIVE+CombatTuning.knife_recovery(slash)
					if ready_at < evade_return:
						evade_return = ready_at
						evade = {"slash":slash,"wait":wait}
					blocked[slot] = true
					open_slots -= 1
			elapsed += dt
			if frame > 0 and probe.phase == "idle": break
	# A physically intercepted bullet takes priority over merely passing it.
	return best if not best.is_empty() else evade

func cut_can_reach(actor: Fighter, target: Fighter, slash: float) -> bool:
	if actor.position.distance_to(target.position) > 150: return false
	var state := CombatState.new()
	state.facing = actor.combat.facing
	state.slash_angle = slash
	state.phase = "knife_active"
	var body: Dictionary = SwordMotion.sample(target.combat,target.velocity.x)
	for index in 9:
		state.remaining = CombatTuning.KNIFE_ACTIVE-float(index)/8*CombatTuning.KNIFE_SWEEP
		var blade: Dictionary = SwordMotion.sample(state)
		if not SwordGeometry.sword_body(actor.position,actor.position,blade,blade,target.position,target.position,body,body,1,1).is_empty(): return true
	return false

func retreat_axis(actor: Fighter,direction: float) -> float:
	var destination: float = actor.position.x-direction*28
	return -direction if destination >= CombatTuning.LEFT_LIMIT and destination <= CombatTuning.RIGHT_LIMIT else 0.0

func intercept_guard(actor: Fighter, target: Fighter, predicted_slash: float = INF) -> float:
	var enemy := CombatState.new()
	enemy.apply_snapshot(target.combat.snapshot())
	if is_finite(predicted_slash):
		enemy.slash_angle = predicted_slash
		enemy.phase = "knife_active"
	var preparation: float = enemy.remaining if enemy.phase == "knife_startup" else 0.0
	enemy.phase = "knife_active"
	var best: float = INF
	var aim: float = actor.combat.guard_angle
	var body: Dictionary = SwordMotion.sample(actor.combat,actor.velocity.x)
	var incoming: Array = []
	var radii: Array[float] = []
	var first_body: float = INF
	for index in 17:
		var age: float = float(index)/16*CombatTuning.KNIFE_SWEEP
		enemy.remaining = CombatTuning.KNIFE_ACTIVE-age
		var blade: Dictionary = SwordMotion.sample(enemy)
		var other: Array[Vector2] = SwordGeometry.points(target.position,blade)
		incoming.append(other); radii.append(float(blade["radius"]))
		var radius: float = maxf(0,float(blade["radius"])-CombatTuning.BODY_GRAZE_MARGIN)
		if first_body == INF and SwordGeometry.body_distance(other[0],other[1],actor.position,body,radius) <= radius: first_body = age
	for angle in [-PI/2,-PI/4,0.0,PI/4,PI/2]:
		var guard: Dictionary = SwordMotion.frame_profile(SwordMotion.nearest_guard(angle)).duplicate()
		guard["facing"] = actor.combat.facing
		var own: Array[Vector2] = SwordGeometry.points(actor.position,guard)
		var first_guard: float = INF
		var nearest: float = INF
		for index in 17:
			var age: float = float(index)/16*CombatTuning.KNIFE_SWEEP
			var other: Array[Vector2] = incoming[index]
			var gap: float = SwordGeometry.segment_distance(own[0],own[1],other[0],other[1])
			nearest = minf(nearest,gap)
			if first_guard == INF and gap <= float(guard["radius"])+radii[index]+CombatTuning.GUARD_MARGIN: first_guard = age
		var turn: float = absf(angle-actor.combat.guard_angle)/CombatTuning.BLADE_TURN_RATE
		var score: float = 1000+nearest+turn*4
		if is_finite(first_guard) and first_guard <= first_body:
			score = maxf(0,turn-preparation-first_guard)*100+first_guard*10+turn
		if score < best: best = score; aim = angle
	return aim

func choose_cut(target: Fighter) -> float:
	if target.combat.posture.begins_with("crouch_"):
		return rng.randf_range(CombatTuning.MIDDLE_CUT_HALF_ANGLE+0.1,PI/2)*(1 if rng.randf() > 0.5 else -1)
	if target.combat.posture.begins_with("sidestep"): return 0.0
	var choices: Array[float] = [-PI/2,0.0,PI/2]
	var selected: float = choices[rng.randi_range(0,2)]
	if SwordMotion.source_family(selected) == last_cut_family and rng.randf() < 0.65:
		selected = choices[(choices.find(selected)+rng.randi_range(1,2))%3]
	return selected

func ready_guard(actor: Fighter,target: Fighter) -> float:
	# Predict from actual released families, rather than chasing every raised
	# ready pose. Reuse physical interception with a hypothetical learned cut.
	var likely: int = 1
	for index in 3:
		if cut_memory[index] > cut_memory[likely]: likely = index
	return intercept_guard(actor,target,[-PI/2,0.0,PI/2][likely])

func hit_delay(actor: Fighter,target: Fighter,slash: float) -> float:
	var state := CombatState.new()
	state.facing = actor.combat.facing; state.slash_angle = slash
	state.phase = "knife_active"
	var body: Dictionary = SwordMotion.sample(target.combat,target.velocity.x)
	for index in 13:
		var age: float = float(index)/12*CombatTuning.KNIFE_SWEEP
		state.remaining = CombatTuning.KNIFE_ACTIVE-age
		var pose: Dictionary = SwordMotion.sample(state)
		var blade: Array[Vector2] = SwordGeometry.points(actor.position,pose)
		var radius: float = maxf(0,float(pose["radius"])-CombatTuning.BODY_GRAZE_MARGIN)
		if SwordGeometry.body_distance(blade[0],blade[1],target.position,body,radius) <= radius: return age
	return INF

func punish_cut(actor: Fighter,target: Fighter,from_dodge: bool = false) -> float:
	var best: float = INF; var selected: float = INF
	for slash in [-PI/2,0.0,PI/2]:
		var state := CombatState.new()
		state.blade_angle = actor.combat.blade_angle; state.guard_angle = actor.combat.guard_angle
		state.begin_knife({"slash":slash},from_dodge)
		var impact: float = state.startup_duration+hit_delay(actor,target,slash)
		if from_dodge: impact += CombatTuning.DODGE_ATTACK_EXIT
		if impact+float(profile["punish_margin"]) < target.combat.remaining and impact < best:
			best = impact; selected = slash
	return selected

func open_cut(actor: Fighter,target: Fighter) -> float:
	var first: float = choose_cut(target)
	var selected: float = INF; var best: float = INF
	for slash in [first,-PI/2,0.0,PI/2]:
		var age: float = hit_delay(actor,target,slash)
		if not is_finite(age): continue
		if target.combat.can_guard():
			var state := CombatState.new()
			state.facing = actor.combat.facing; state.slash_angle = slash; state.phase = "knife_active"
			var guard: Dictionary = SwordMotion.sample(target.combat,target.velocity.x)
			var guarded: bool = false
			var own: Array[Vector2] = SwordGeometry.points(target.position,guard)
			for index in 9:
				state.remaining = CombatTuning.KNIFE_ACTIVE-age*float(index)/8
				var blade: Array[Vector2] = SwordGeometry.points(actor.position,SwordMotion.sample(state))
				if SwordGeometry.segment_distance(blade[0],blade[1],own[0],own[1]) <= CombatTuning.SWORD_RADIUS*2+CombatTuning.GUARD_MARGIN:
					guarded = true; break
			if guarded: continue
		var state := CombatState.new(); state.blade_angle = actor.combat.blade_angle
		state.choose_windup(slash)
		var score: float = state.startup_duration+age
		if SwordMotion.source_family(slash) == last_cut_family: score += 0.02
		if score < best: best = score; selected = slash
	if is_finite(selected): return selected
	# Occasionally probe a closed guard, but spend the normal attack interval.
	return 0.0 if rng.randf() < 0.12 and cut_can_reach(actor,target,0.0) else INF
