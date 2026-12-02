class_name SwordMotion
extends RefCounted

# Original-frame geometry is shared by rendering and authoritative collision.
const PATH := "res://assets/local_first_cut/sword_profiles.json"
const GUARDS: Array[String] = ["spr_phigh", "spr_phighmid", "spr_pmid", "spr_pmidlow", "spr_plow"]
static var profiles: Dictionary = {}
static var initialized: bool = false
static var cached: Dictionary = {}

static func ensure_loaded() -> void:
	if initialized: return
	initialized = true
	if FileAccess.file_exists(PATH):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if data is Dictionary: profiles = data.get("profiles", {})

static func frame_profile(animation: String, frame: int = 0) -> Dictionary:
	ensure_loaded()
	var key: String = animation + ":" + str(frame)
	if cached.has(key): return cached[key]
	var result: Dictionary = {"grip": Vector2(14, -28), "angle": -0.75, "length": 32.0,"radius":CombatTuning.SWORD_RADIUS,"boxes":[], "grip_pixel": Vector2(20, 12), "body": PackedVector2Array([Vector2(-12,-48), Vector2(12,-48),Vector2(12,-2),Vector2(-12,-2)])}
	if profiles.has(animation):
		var frames: Array = profiles[animation]
		var raw: Dictionary = frames[clampi(frame, 0, frames.size()-1)]
		if raw.has("grip"):
			result["grip"] = Vector2(raw["grip"][0], raw["grip"][1])
			result["angle"] = float(raw["angle"])
			result["length"] = float(raw["length"])
			result["radius"] = float(raw.get("radius",CombatTuning.SWORD_RADIUS))
			result["grip_pixel"] = Vector2(raw["grip_pixel"][0], raw["grip_pixel"][1])
		var polygon := PackedVector2Array()
		for point in raw.get("body", []): polygon.append(Vector2(point[0], point[1]))
		if polygon.size() >= 3: result["body"] = polygon
		var boxes: Array[Rect2] = []
		for box in raw.get("body_boxes",[]): boxes.append(Rect2(box[0],box[1],box[2],box[3]))
		result["boxes"] = boxes
		if raw.has("slash_box"):
			var box: Array = raw["slash_box"]
			result["slash_box"] = Rect2(box[0],box[1],box[2],box[3])
	result.merge(SwordGeometry.cache_body_rows(result["boxes"]))
	cached[key] = result
	return result

# Control coordinate is limited to the forward half-wheel. It is not blade angle.
static func nearest_guard(control: float) -> String:
	return GUARDS[clampi(roundi((control+PI/2)/PI*4),0,4)]

static func source_family(slash: float) -> String:
	return ["spr_phigh","spr_pmid","spr_plow"][CombatTuning.cut_family(slash)]

static func guard_family(angle: float) -> String:
	return "spr_phigh" if angle < -PI/6 else ("spr_plow" if angle > PI/6 else "spr_pmid")

static func winding_angle(slash: float) -> float:
	return float(frame_profile(source_family(slash)+"s",0)["angle"])

static func active_angle(slash: float, progress: float, _start: float) -> float:
	var first: float = float(frame_profile(source_family(slash)+"s",1)["angle"])
	var last: float = float(frame_profile(source_family(slash)+"s",2)["angle"])
	# Reconstruct forward swings beneath the source motion blur. Endpoints
	# alone (both behind the fighter for a down cut) cannot define its arc.
	if source_family(slash) == "spr_phigh":
		return lerpf(first,TAU+0.35,progress*2) if progress < 0.5 else lerpf(TAU+0.35,last+TAU,(progress-0.5)*2)
	if source_family(slash) == "spr_plow":
		return lerpf(first,-TAU-0.25,progress*2) if progress < 0.5 else lerpf(-TAU-0.25,last-TAU,(progress-0.5)*2)
	return lerpf(first,last+TAU,progress)

static func finish_angle(slash: float, _start: float) -> float:
	return float(frame_profile(source_family(slash)+"s",3)["angle"])

static func slash_index(state: RefCounted) -> float:
	match state.phase:
		"knife_startup": return -state.remaining*CombatTuning.SLASH_FPS
		"knife_active": return (CombatTuning.KNIFE_ACTIVE-state.remaining)*CombatTuning.SLASH_FPS
		"knife_recovery": return (CombatTuning.KNIFE_ACTIVE+CombatTuning.knife_recovery(state.slash_angle)-state.remaining)*CombatTuning.SLASH_FPS
	return 0.0

static func sample(state: RefCounted, moving: float = 0.0) -> Dictionary:
	if state.phase == "reload" and state.health > 0: return ReloadMotion.sample(state)
	if state.phase == "stunned" and state.hitstop_remaining > 0 and not state.frozen_cut.is_empty():
		var frozen: Dictionary = state.frozen_cut.duplicate()
		var original: Dictionary = frame_profile(frozen["animation"],frozen["frame"])
		frozen.merge({"native":original,"body":original["body"],"boxes":original["boxes"],"phase":state.phase,"show_slash":true})
		return frozen
	var animation: String = nearest_guard(state.guard_angle)
	var frame: int = 0
	var active: bool = state.phase == "knife_active"
	var index: float = slash_index(state)
	var progress: float = 0
	if state.posture.begins_with("sidestep") and state.phase == "idle":
		animation = "spr_pdodge2"
		if state.posture == "sidestep_enter": frame = 0
		elif state.posture == "sidestep_exit": frame = 1 if state.posture_time > state.posture_exit_duration*0.5 else 2
		else: frame = 1
	elif state.posture != "stand" and state.phase in ["idle","block_recovery"]:
		animation = {"spr_phigh":"spr_pdodgehigh","spr_pmid":"spr_pdodge","spr_plow":"spr_pdodgelow"}[guard_family(state.guard_angle)]
		if state.posture == "crouch_enter": frame = 0
		elif state.posture == "crouch_exit": frame = 1 if state.posture_time > state.posture_exit_duration*0.5 else 2
		else: frame = 1
	elif state.phase.begins_with("knife"):
		animation = source_family(state.slash_angle)+"s"
		match state.phase:
			"knife_startup":
				# Source player Step creates obj_slash at image_index 2. Both
				# preceding arm frames belong to preparation, not live damage.
				var preparation: float = state.startup_pose_offset+(2-state.startup_pose_offset)*clampf(1-state.remaining/state.startup_duration,0,1)
				frame = mini(1,int(preparation))
				if state.windup_transition_left > 0:
					var from_high: bool = state.windup_from < -PI/6
					var to_high: bool = CombatTuning.cut_family(state.slash_angle) == 0
					var spans_both: bool = absf(state.windup_from-state.slash_angle) > PI*0.6
					var early: bool = state.windup_transition_left > state.windup_transition_duration*0.5
					animation = "spr_phighmid2" if (from_high if spans_both and early else to_high or from_high and not spans_both) else "spr_pmidlow2"
			"knife_active":
				progress = clampf(index/2.0,0,1)
				frame = 2 if index < 2.0-0.000001 else 3
			_:
				progress = clampf(1.0-state.remaining/CombatTuning.knife_recovery(state.slash_angle),0,1)
				frame = 3
				# Keep source follow-through, then original return/guard frames.
				if progress >= 0.5:
					frame = 0
					if progress < 0.7:
						animation = "spr_pmidlow2" if CombatTuning.cut_family(state.slash_angle) == 0 else ("spr_phighmid2" if CombatTuning.cut_family(state.slash_angle) == 2 else "spr_pmid")
					elif progress < 0.85:
						animation = "spr_phighmid" if state.target_angle < -PI/6 else ("spr_pmidlow" if state.target_angle > PI/6 else "spr_pmid")
					else: animation = nearest_guard(state.target_angle)
	elif state.phase.begins_with("gun"):
		var gun: Dictionary = GunMotion.sample(state)
		animation = gun["animation"]; frame = gun["frame"]
	elif state.health <= 0:
		animation = "spr_pdie2"; frame = mini(13,int(state.view_clock*18))
	elif state.phase in ["block_recovery","hurt","stunned"]:
		animation = state.reaction_animation if state.phase != "hurt" and not state.reaction_animation.is_empty() else guard_family(state.guard_angle)+"b"
		frame = mini(1,int(state.view_clock*16))
		if state.phase == "stunned" and not state.frozen_cut.is_empty():
			frame = state.reaction_frame
			if state.remaining <= CombatTuning.CLASH_RETURN:
				animation = nearest_guard(lerpf(state.return_guard,state.target_angle,clampf(1-state.remaining/CombatTuning.CLASH_RETURN,0,1)))
				frame = 0
	elif state.step_remaining > 0 or state.step_motion_time > 0:
		var fraction: float = clampf(1-state.step_remaining/CombatTuning.STEP_DURATION,0,1)
		if state.step_kind == "back":
			animation = {"spr_phigh":"spr_pbackstephigh","spr_pmid":"spr_pbackstep","spr_plow":"spr_pbacksteplow"}[guard_family(state.guard_angle)]
			frame = mini(2,int(fraction*3))
		else:
			# Turn sideways, travel, then recover; pose geometry follows the
			# same source frame. This is a step, with no dodge state/immunity.
			animation = "spr_pdodge2"
			frame = 0 if fraction < 0.20 else (1 if fraction < 0.75 else 2)
	elif absf(moving) > 5:
		var walk: String = "h" if state.guard_angle < -PI/6 else ("l" if state.guard_angle > PI/6 else "m")
		animation = "spr_pwalk"+walk+("1" if moving*state.facing > 0 else "2")
		frame = int(state.walk_distance/CombatTuning.WALK_CYCLE_DISTANCE*8)%8
		# Keep all five native guard poses while walking. Intermediate arms
		# retain the walking leg phase; collision reads these same final pixels.
		var guard: String = nearest_guard(state.guard_angle)
		if guard in ["spr_phighmid","spr_pmidlow"]:
			var transition: String = guard.replace("spr_","adapt_")+"walk"+("1" if moving*state.facing > 0 else "2")
			ensure_loaded()
			if profiles.has(transition): animation = transition
			else:
				animation = guard+"walk"
				frame = 0
		else:
			walk = "h" if guard == "spr_phigh" else ("l" if guard == "spr_plow" else "m")
			animation = "spr_pwalk"+walk+("1" if moving*state.facing > 0 else "2")
	var profile: Dictionary = frame_profile(animation,frame)
	var grip: Vector2 = profile["grip"]
	var angle: float = profile["angle"]
	var length: float = profile["length"]
	if active and frame == 2:
		# Motion-blurred source cuts show before/after arm frames. Sweep the
		# physical blade between them; never rotate a detached visible blade.
		var first: Dictionary = frame_profile(source_family(state.slash_angle)+"s",1)
		var last: Dictionary = frame_profile(source_family(state.slash_angle)+"s",2)
		grip = Vector2(first["grip"]).lerp(last["grip"],progress)
		if source_family(state.slash_angle) != "spr_pmid":
			var middle: Vector2 = frame_profile("spr_pmid")["grip"]
			grip = Vector2(first["grip"]).lerp(middle,progress*2) if progress < 0.5 else middle.lerp(last["grip"],(progress-0.5)*2)
		angle = active_angle(state.slash_angle,progress,state.action_start_angle)
		length = lerpf(first["length"],last["length"],progress)
	var result: Dictionary = {"animation":animation,"frame":frame,"grip":grip,"angle":angle,"length":length,"radius":profile["radius"],"boxes":profile["boxes"],"body":profile["body"],"native":profile,"facing":state.facing,"phase":state.phase,"linear_cut":false}
	result["cut_animation"] = source_family(state.slash_angle)+"s"
	result["slash_index"] = index
	result["slash_frame"] = clampi(int(maxf(0,index+0.000001)),0,2)
	result["cut_progress"] = progress if active else (0.0 if state.phase == "knife_startup" else 1.0)
	return result

static func contact_pose(previous: Dictionary, current: Dictionary, time: float) -> Dictionary:
	var index: float = lerpf(previous["slash_index"],current["slash_index"],time)
	var geometry: Dictionary = SwordGeometry.at(previous,current,time)
	geometry.merge({"animation":current["cut_animation"],"frame":2 if index < 2.0 else 3,"slash_index":index,"slash_frame":clampi(int(maxf(0,index+0.000001)),0,2),"slash_animation":String(current["cut_animation"]).replace("spr_p","spr_")})
	return geometry

static func recoil_pose(contact: Dictionary, slash: float) -> Dictionary:
	# Choose an existing source response closest to the arm/weapon at impact.
	# A late cut can settle in its original follow-through instead of jumping up.
	var family: String = source_family(slash)
	var native: Dictionary = frame_profile(contact["animation"],contact["frame"])
	var candidates: Array = [[family+"b",0],[family+"b2",0],[family+"s",3]]
	var best: float = INF
	var result: Dictionary = {}
	for candidate in candidates:
		var pose: Dictionary = frame_profile(candidate[0],candidate[1])
		var score: float = Vector2(native["grip"]).distance_to(pose["grip"])
		if score < best:
			best = score
			result = {"animation":candidate[0],"frame":candidate[1],"return_guard":0.0}
	var response: Dictionary = frame_profile(result["animation"],result["frame"])
	best = INF
	for index in GUARDS.size():
		var distance: float = Vector2(response["grip"]).distance_to(frame_profile(GUARDS[index])["grip"])
		if distance < best:
			best = distance
			result["return_guard"] = -PI/2+index*PI/4
	return result
