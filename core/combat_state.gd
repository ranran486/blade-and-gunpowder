class_name CombatState
extends RefCounted

# Compatibility/presentation bands. Source height is derived from the guard pose.
enum Stance { HIGH, MIDDLE, LOW }
var health: int = CombatTuning.HEALTH
var ammo: int = CombatTuning.AMMO
var facing: int = 1
var stance: int = Stance.MIDDLE
var action_stance: int = Stance.MIDDLE
var phase: String = "idle"
var remaining: float = 0.0
var counter_remaining: float = 0.0
var shot_cooldown: float = 0.0
var action_id: int = 0
var hit_targets: Dictionary = {}
var blade_angle: float = -0.79
var target_angle: float = 0.0
var guard_angle: float = 0.0
var slash_angle: float = 0.0
var action_start_angle: float = -0.79
var startup_duration: float = CombatTuning.KNIFE_STARTUP
var view_clock: float = 0.0
var hitstop_remaining: float = 0.0
var reaction_animation: String = ""
var reaction_frame: int = 0
var frozen_cut: Dictionary = {}
var return_guard: float = 0.0
var recoil_remaining: float = 0.0
var recoil_time_left: float = 0.0
var recoil_step: float = 0.0
var posture: String = "stand"
var posture_time: float = 0.0
var auto_dodge_kind: String = ""
var auto_dodge_remaining: float = 0.0
var posture_exit_duration: float = CombatTuning.CROUCH_EXIT
var queued_knife: Dictionary = {}
var dodge_attack_latched: bool = false
var walk_distance: float = 0.0
var windup_from: float = 0.0
var windup_transition_left: float = 0.0
var windup_transition_duration: float = 0.0
var death_visual: Dictionary = {}
var step_remaining: float = 0.0
var step_axis: float = 0.0
var step_kind: String = ""
var step_cooldown: float = 0.0
var step_motion_time: float = 0.0
var startup_pose_offset: float = 0.0
var buffered_evasion: Dictionary = {}
var gun_shots: int = 0
var gun_queued: bool = false
var gun_clock: float = 0.0
var gun_last_fire: float = 0.0
var gun_angle: float = 0.0
var gun_dodge_until: float = 0.0
var contact_kind: String = ""
var contact_age: float = 10.0
var contact_defender: bool = false
var cutting_bullet: bool = false
var reload_clock: float = 0.0
var reload_loaded: bool = false

func can_reload() -> bool:
	return health > 0 and ammo < CombatTuning.AMMO and phase == "idle" and posture == "stand" and queued_knife.is_empty() and step_remaining <= 0 and step_motion_time <= 0

func clear_reload() -> void:
	reload_clock = 0.0
	reload_loaded = false

func cancel_reload() -> void:
	if phase == "reload":
		phase = "idle"; remaining = 0.0
		guard_angle = 0.0; target_angle = 0.0
	clear_reload()

func advance_reload(delta: float) -> Array[String]:
	var events: Array[String] = []
	reload_clock = minf(CombatTuning.RELOAD_DURATION,reload_clock+delta)
	view_clock = reload_clock
	remaining = maxf(0,CombatTuning.RELOAD_DURATION-reload_clock)
	if not reload_loaded and reload_clock >= CombatTuning.RELOAD_LOAD_TIME-0.000001:
		ammo = CombatTuning.AMMO
		reload_loaded = true
		events.append("reload_loaded")
	if remaining <= 0.000001:
		phase = "idle"; remaining = 0.0
		guard_angle = 0.0; target_angle = 0.0
		stance = Stance.MIDDLE
	return events

func can_repeat_gun() -> bool:
	return health > 0 and phase == "gun_recovery" and ammo > 0 and not gun_queued and gun_clock-gun_last_fire < CombatTuning.GUN_HOLSTER_START-0.000001

func gun_sidestep() -> bool:
	return health > 0 and phase.begins_with("gun") and gun_clock >= CombatTuning.GUN_DODGE_START and gun_clock < minf(gun_dodge_until,CombatTuning.GUN_DODGE_START+CombatTuning.GUN_DODGE_LIMIT)-0.000001

func clear_gun() -> void:
	gun_queued = false
	gun_dodge_until = 0.0

func advance_gun(delta: float, command: Dictionary) -> Array[String]:
	var events: Array[String] = []
	if bool(command.get("gun",false)) and can_repeat_gun():
		gun_queued = true
		gun_dodge_until = minf(gun_last_fire+CombatTuning.GUN_REPEAT_INTERVAL+CombatTuning.GUN_DODGE_AFTER_SHOT,CombatTuning.GUN_DODGE_START+CombatTuning.GUN_DODGE_LIMIT)
	var end: float = gun_clock+delta
	if phase == "gun_startup" and end >= CombatTuning.GUN_STARTUP-0.000001:
		gun_last_fire = CombatTuning.GUN_STARTUP
		phase = "gun_recovery"
		ammo -= 1; gun_shots = 1
		shot_cooldown = CombatTuning.GUN_INTERVAL
		events.append("gun")
	if phase == "gun_recovery" and gun_queued and end >= gun_last_fire+CombatTuning.GUN_REPEAT_INTERVAL-0.000001:
		gun_last_fire += CombatTuning.GUN_REPEAT_INTERVAL
		gun_queued = false
		ammo -= 1; gun_shots += 1
		shot_cooldown = CombatTuning.GUN_INTERVAL
		events.append("gun")
	gun_clock = end
	remaining = maxf(0.0,(CombatTuning.GUN_STARTUP if phase == "gun_startup" else gun_last_fire+CombatTuning.GUN_RECOVERY)-gun_clock)
	if remaining <= 0.000001:
		phase = "idle"
		guard_angle = target_angle
		clear_gun()
	return events

func can_prepare_evasion() -> bool:
	return health > 0 and posture == "stand" and queued_knife.is_empty() and step_remaining <= 0 and phase in ["idle","knife_startup","knife_active","knife_recovery","block_recovery","stunned"]

func evasion_wait() -> float:
	match phase:
		"knife_active": return hitstop_remaining+remaining+CombatTuning.knife_recovery(slash_angle)
		"knife_recovery","block_recovery","stunned": return hitstop_remaining+remaining
	return INF

func buffer_evasion(command: Dictionary) -> void:
	if not can_prepare_evasion() or bool(command.get("cancel_dodge",false)): return
	var wait: float = evasion_wait()
	var window: float = CombatTuning.KNIFE_RECOVERY_EVASION_BUFFER if phase in ["knife_active","knife_recovery"] else CombatTuning.EVASION_BUFFER
	if wait > window+0.000001: return
	if bool(command.get("dodge",false)):
		buffered_evasion = {"kind":"bullet_dodge","slash":float(command.get("slash",legacy_aim(stance)))} if bool(command.get("bullet_dodge",false)) else {"kind":"dodge"}
	else:
		var axis: float = float(command.get("step",0.0))
		if bool(command.get("step_relative",false)): axis *= facing
		if axis*facing < 0 and step_cooldown <= wait and buffered_evasion.get("kind","") not in ["dodge","bullet_dodge"]:
			buffered_evasion = {"kind":"back","axis":signf(axis)}

func start_buffered_evasion(command: Dictionary, delta: float) -> void:
	if phase != "idle" or buffered_evasion.is_empty(): return
	var request: Dictionary = buffered_evasion.duplicate()
	buffered_evasion.clear()
	if not can_prepare_evasion(): return
	if request["kind"] == "bullet_dodge":
		request["bullet_dodge_lunge"] = bool(command.get("bullet_dodge_lunge",false))
		begin_bullet_evasion(request)
	elif request["kind"] == "dodge":
		# Resolve the evasion against the opponent at execution, not the
		# earlier input frame. The host supplies the current threat each slice.
		auto_dodge_kind = "sidestep" if command.get("dodge_kind","") == "sidestep" else "crouch"
		auto_dodge_remaining = clampf(float(command.get("dodge_duration",CombatTuning.AUTO_DODGE_HOLD)),CombatTuning.EMPTY_DODGE_HOLD,CombatTuning.AUTO_DODGE_HOLD)
		advance_posture(0.0,auto_dodge_kind == "crouch",auto_dodge_kind == "sidestep")
	elif step_cooldown <= 0:
		begin_step(float(request["axis"]))
		step_motion_time = minf(delta,step_remaining)
		step_remaining -= step_motion_time

func cancel_step() -> void:
	step_remaining = 0.0
	step_motion_time = 0.0
	step_kind = ""
	step_axis = 0.0

func begin_step(axis: float) -> void:
	step_axis = signf(axis)
	step_kind = "forward" if step_axis*facing > 0 else "back"
	step_remaining = CombatTuning.STEP_DURATION
	step_cooldown = CombatTuning.STEP_COOLDOWN

static func legacy_aim(index: int) -> float:
	return [-PI/2,0.0,PI/2][clampi(index,0,2)]

func can_adjust_pose() -> bool:
	return phase == "idle" and queued_knife.is_empty()

func can_start_knife() -> bool:
	return health > 0 and phase == "idle" and queued_knife.is_empty()

func can_release_knife() -> bool:
	return can_start_knife() or health > 0 and phase == "block_recovery" and counter_remaining > 0 and queued_knife.is_empty()

func choose_windup(angle: float) -> void:
	slash_angle = clampf(angle,CombatTuning.AIM_MIN,CombatTuning.AIM_MAX)
	action_start_angle = blade_angle
	startup_duration = clampf(CombatTuning.knife_startup_floor(slash_angle)-0.02+absf(angle_difference(action_start_angle,SwordMotion.winding_angle(slash_angle)))/CombatTuning.BLADE_TURN_RATE,CombatTuning.knife_startup_floor(slash_angle),0.35)

func prepare_windup_transition(from: float) -> void:
	windup_from = from
	windup_transition_duration = minf(0.12,startup_duration*0.4) if SwordMotion.guard_family(from) != SwordMotion.source_family(slash_angle) else 0.0
	windup_transition_left = windup_transition_duration

func can_guard() -> bool:
	return health > 0 and phase in ["idle", "knife_startup"] and not posture.begins_with("sidestep") and queued_knife.is_empty()

func cancel_posture() -> void:
	cancel_step()
	buffered_evasion.clear()
	posture = "stand"
	posture_time = 0.0
	auto_dodge_kind = ""
	auto_dodge_remaining = 0.0
	queued_knife.clear()
	dodge_attack_latched = false

func advance_posture(delta: float, crouch_held: bool, sidestep_held: bool = false) -> void:
	var wanted: String = ("crouch" if crouch_held else ("sidestep" if sidestep_held else "")) if queued_knife.is_empty() and not dodge_attack_latched else ""
	if posture != "stand" and not wanted.is_empty() and posture.split("_")[0] != wanted:
		# The gesture can cross its neutral band for a tick during transfer.
		# A return already in progress must not force a standing gap either.
		posture = wanted+"_enter" if posture.ends_with("_enter") else wanted+"_hold"
		if posture.ends_with("_hold"): posture_time = 0.0
	if posture.ends_with("_enter") or posture.ends_with("_exit"):
		posture_time = maxf(0.0,posture_time-delta)
		if posture_time <= 0.000001:
			posture = posture.replace("_enter","_hold") if posture.ends_with("_enter") else "stand"
	if posture == "stand" and not wanted.is_empty():
		posture = wanted+"_enter"
		posture_time = CombatTuning.CROUCH_ENTER
	elif posture.ends_with("_enter") or posture.ends_with("_hold"):
		var kind: String = posture.split("_")[0]
		if wanted != kind:
			posture = kind+"_exit"
			posture_exit_duration = CombatTuning.CROUCH_EXIT
			posture_time = posture_exit_duration

func begin_knife(command: Dictionary, from_crouch: bool = false) -> void:
	choose_windup(float(command.get("slash",legacy_aim(stance))))
	startup_pose_offset = 0.0
	var startup: float = startup_duration
	if counter_remaining > 0:
		# Native entry: min(.5, family offset + ceil(count/8*10)/13).
		# Our remaining-time -> count mapping is explicitly a mobile calibration;
		# native alarms/variable animation speeds are not fully recovered.
		var count: float = clampf(counter_remaining/CombatTuning.COUNTER_WINDOW*8,0,8)
		var offset: float = [0.1,0.0,0.2][CombatTuning.cut_family(slash_angle)]
		startup_pose_offset = minf(0.5,offset+ceilf(count/8*10)/13)
		startup *= (2-startup_pose_offset)/2
	elif from_crouch:
		startup = maxf(0.07,startup_duration*0.55)
	startup_duration = startup
	prepare_windup_transition(guard_angle)
	counter_remaining = 0.0
	start_action("knife_startup",startup)

func begin_bullet_evasion(command: Dictionary) -> void:
	# Explicit evade input owns the body motion. A normal sword cut can still
	# shatter/reflect, but never silently turns into a forward evade.
	begin_knife(command)
	cutting_bullet = true
	if bool(command.get("bullet_dodge_lunge",false)) and step_cooldown <= 0: begin_step(float(facing))

func advance(delta: float, command: Dictionary) -> Array[String]:
	# Held defense never cancels an evade cut. It becomes a posture at idle.
	if bool(command.get("defense_hold",false)) and not bool(command.get("cancel_dodge",false)):
		command = command.duplicate()
		if phase == "idle":
			command["crouch"] = command.get("dodge_kind","") != "sidestep"
			command["sidestep"] = command.get("dodge_kind","") == "sidestep"
	var events: Array[String] = []
	contact_age = minf(10.0,contact_age+delta)
	if not phase.begins_with("knife"): cutting_bullet = false
	recoil_step = 0.0
	step_motion_time = 0.0
	step_cooldown = maxf(0.0,step_cooldown-delta)
	# Cancel the right-hand release without disturbing a held left-hand crouch.
	if bool(command.get("cancel_knife",false)): queued_knife.clear()
	if bool(command.get("cancel_dodge",false)): cancel_posture()
	if health <= 0:
		cancel_posture()
		clear_gun()
		clear_reload()
		phase = "dead"
		return events
	if phase == "reload":
		shot_cooldown = maxf(0.0,shot_cooldown-delta)
		return advance_reload(delta)
	if bool(command.get("bullet_dodge",false)) and bool(command.get("dodge",false)) and not bool(command.get("cancel_dodge",false)) and can_prepare_evasion() and phase in ["idle","knife_startup"]:
		begin_bullet_evasion(command)
		command = command.duplicate()
		for key in ["dodge","crouch","sidestep","knife","gun"]: command[key] = false
	buffer_evasion(command)
	# A deliberate release armed before the block can wait for its short
	# recovery, including hitstop. Other busy phases still discard attacks.
	if phase == "block_recovery" and counter_remaining > 0 and queued_knife.is_empty() and buffered_evasion.is_empty() and bool(command.get("knife",false)) and not bool(command.get("cancel_knife",false)):
		queued_knife = {"slash":float(command.get("slash",legacy_aim(stance))),"aim":target_angle,"counter_release":true}
	if phase == "idle" and posture != "stand" and queued_knife.is_empty() and bool(command.get("knife",false)) and not bool(command.get("cancel_knife",false)):
		queue_rise_cut(command)
	counter_remaining = maxf(0.0, counter_remaining - delta)
	shot_cooldown = maxf(0.0, shot_cooldown - delta)
	if hitstop_remaining > 0:
		var frozen: float = minf(delta,hitstop_remaining)
		hitstop_remaining -= frozen
		delta -= frozen
		if delta <= 0.000001: return events
	view_clock += delta
	var requested_step: float = float(command.get("step",0.0))
	if bool(command.get("step_relative",false)): requested_step *= facing
	if requested_step != 0 and phase == "idle" and posture == "stand" and step_remaining <= 0 and step_cooldown <= 0 and queued_knife.is_empty() and not bool(command.get("dodge",false)) and not bool(command.get("cancel_dodge",false)):
		begin_step(requested_step)
	if step_remaining > 0:
		step_motion_time = minf(delta,step_remaining)
		step_remaining = maxf(0.0,step_remaining-delta)
		if phase == "idle" and queued_knife.is_empty() and bool(command.get("knife",false)) and not bool(command.get("cancel_knife",false)):
			queued_knife = {"slash":float(command.get("slash",legacy_aim(stance))),"aim":target_angle,"step_release":true}
	elif step_motion_time <= 0:
		step_kind = ""
	if recoil_time_left > 0:
		recoil_step = recoil_remaining*minf(1.0,delta/recoil_time_left)
		recoil_remaining -= recoil_step
		recoil_time_left = maxf(0.0,recoil_time_left-delta)
	windup_transition_left = maxf(0,windup_transition_left-delta)
	# Only the simulation supplies the type, from the opponent's committed
	# state at the beginning of the slice. Busy evasions use buffer_evasion.
	var new_dodge: bool = bool(command.get("dodge",false)) and not bool(command.get("cancel_dodge",false)) and phase in ["idle","knife_startup"] and posture == "stand" and queued_knife.is_empty()
	if new_dodge:
		cancel_step()
		auto_dodge_kind = "sidestep" if command.get("dodge_kind","") == "sidestep" else "crouch"
		auto_dodge_remaining = clampf(float(command.get("dodge_duration",CombatTuning.AUTO_DODGE_HOLD)),CombatTuning.EMPTY_DODGE_HOLD,CombatTuning.AUTO_DODGE_HOLD)
	else: auto_dodge_remaining = maxf(0,auto_dodge_remaining-delta)
	var automatic: bool = auto_dodge_remaining > 0
	var crouch_held: bool = auto_dodge_kind == "crouch" if automatic else bool(command.get("crouch",false))
	var sidestep_held: bool = auto_dodge_kind == "sidestep" if automatic else bool(command.get("sidestep",false))
	# Offensive requests still require idle at entry. Late evasions have their
	# own one-shot buffer and may start on this slice's recovery boundary.
	var was_dodging: bool = posture != "stand"
	var dodge_requested: bool = crouch_held or sidestep_held
	if not dodge_requested: dodge_attack_latched = false
	if dodge_requested and not dodge_attack_latched and not was_dodging and phase == "knife_startup":
		phase = "idle"
		remaining = 0.0
		windup_transition_left = 0.0
		clear_contact()
	var was_idle: bool = phase == "idle"
	if phase.begins_with("gun"):
		events.append_array(advance_gun(delta,command))
	elif not was_idle:
		remaining -= delta
		while remaining <= 0.000001 and phase != "idle":
			match phase:
				"knife_startup":
					phase = "knife_active"
					remaining += CombatTuning.KNIFE_ACTIVE
				"knife_active":
					phase = "knife_recovery"
					remaining += CombatTuning.knife_recovery(slash_angle)
				_:
					if phase == "knife_recovery" or not frozen_cut.is_empty(): guard_angle = target_angle
					phase = "idle"
					remaining = 0.0
					clear_contact()
	if phase == "block_recovery" and posture != "stand": advance_posture(delta,crouch_held,sidestep_held)
	if not was_idle:
		start_buffered_evasion(command,delta)
		if phase == "idle" and bool(command.get("defense_hold",false)) and not bool(command.get("cancel_dodge",false)):
			advance_posture(0.0,command.get("dodge_kind","") != "sidestep",command.get("dodge_kind","") == "sidestep")
	if was_idle:
		advance_posture(delta,crouch_held,sidestep_held)
		var requested: int = int(command.get("stance", stance))
		if requested in [Stance.HIGH, Stance.MIDDLE, Stance.LOW]:
			stance = requested
		if queued_knife.is_empty() and command.has("aim"):
			target_angle = clampf(float(command["aim"]),CombatTuning.AIM_MIN,CombatTuning.AIM_MAX)
		elif queued_knife.is_empty() and command.has("stance"):
			target_angle = legacy_aim(requested)
		guard_angle = move_toward(guard_angle,target_angle,CombatTuning.BLADE_TURN_RATE*delta)
		blade_angle = float(SwordMotion.sample(self)["angle"])
		if bool(command.get("reload",false)) and can_reload() and not dodge_requested and not was_dodging:
			start_action("reload",CombatTuning.RELOAD_DURATION)
			return events
		# Exactly one intentional release can request a rise-then-cut. Retain its
		# direction; continued dodge input cannot cancel this requested return.
		if not queued_knife.is_empty() and posture == "stand" and step_remaining <= 0 and step_motion_time <= 0:
			var request: Dictionary = queued_knife.duplicate()
			queued_knife.clear()
			begin_knife(request,not bool(request.get("step_release",false)) and not bool(request.get("counter_release",false)))
			dodge_attack_latched = dodge_requested
		elif bool(command.get("knife",false)) and not bool(command.get("cancel_knife",false)) and queued_knife.is_empty() and step_remaining <= 0 and step_motion_time <= 0:
			if posture == "stand": begin_knife(command)
			else:
				queue_rise_cut(command)
		elif posture == "stand" and step_remaining <= 0 and step_motion_time <= 0 and not was_dodging and bool(command.get("gun", false)) and ammo > 0 and shot_cooldown <= CombatTuning.GUN_STARTUP + 0.000001:
			start_action("gun_startup", CombatTuning.GUN_STARTUP)
	blade_angle = float(SwordMotion.sample(self)["angle"])
	if posture == "stand" and auto_dodge_remaining <= 0: auto_dodge_kind = ""
	return events

func queue_rise_cut(command: Dictionary) -> void:
	queued_knife = {"slash":float(command.get("slash",legacy_aim(stance))),"aim":target_angle}
	auto_dodge_remaining = 0.0
	auto_dodge_kind = ""
	if not posture.ends_with("_exit"):
		posture = posture.split("_")[0]+"_exit"
		posture_exit_duration = CombatTuning.DODGE_ATTACK_EXIT
		posture_time = posture_exit_duration
	elif posture_time > CombatTuning.DODGE_ATTACK_EXIT:
		# Preserve the current return frame instead of restarting the rise.
		var progress: float = posture_time/posture_exit_duration
		posture_exit_duration = CombatTuning.DODGE_ATTACK_EXIT
		posture_time = progress*posture_exit_duration

func start_action(next_phase: String, duration: float) -> void:
	clear_gun()
	clear_reload()
	if next_phase in ["knife_startup","gun_startup"]:
		contact_kind = ""; contact_age = 10.0; cutting_bullet = false
	if next_phase == "gun_startup":
		gun_shots = 0; gun_clock = CombatTuning.GUN_STARTUP-duration; gun_last_fire = 0.0; gun_angle = 0.0
		gun_dodge_until = CombatTuning.GUN_STARTUP+CombatTuning.GUN_DODGE_AFTER_SHOT
	cancel_posture()
	clear_contact()
	recoil_step = 0.0
	phase = next_phase
	remaining = duration
	action_stance = stance
	action_id += 1
	view_clock = 0.0
	hit_targets.clear()

func block_contact(hitstop: float = 0.0) -> void:
	cancel_step()
	buffered_evasion.clear()
	queued_knife.clear()
	clear_contact()
	phase = "block_recovery"
	remaining = CombatTuning.BLOCK_RECOVERY
	counter_remaining = CombatTuning.COUNTER_WINDOW
	hitstop_remaining = hitstop
	reaction_animation = SwordMotion.guard_family(guard_angle)+"b2"
	reaction_frame = 0
	view_clock = 0

func stun(duration: float, hitstop: float = 0.0) -> void:
	if health > 0:
		clear_gun()
		clear_reload()
		cancel_posture()
		clear_contact()
		recoil_step = 0.0
		reaction_animation = (SwordMotion.source_family(slash_angle) if phase.begins_with("knife") else SwordMotion.guard_family(guard_angle))+"b"
		reaction_frame = 0
		phase = "stunned"
		remaining = duration
		counter_remaining = 0.0
		hitstop_remaining = hitstop
		view_clock = 0

func clear_contact() -> void:
	frozen_cut = {}
	recoil_remaining = 0.0
	recoil_time_left = 0.0

func clash_contact(pose: Dictionary) -> void:
	stun(CombatTuning.CLASH_STUN,CombatTuning.SWORD_HITSTOP)
	frozen_cut = pose.duplicate(true)
	var response: Dictionary = SwordMotion.recoil_pose(pose,slash_angle)
	reaction_animation = response["animation"]
	reaction_frame = response["frame"]
	return_guard = response["return_guard"]
	recoil_remaining = -facing*CombatTuning.CLASH_PUSH
	recoil_time_left = CombatTuning.CLASH_STUN

func mark_contact(kind: String,defender: bool) -> void:
	contact_kind = kind; contact_age = 0.0; contact_defender = defender
	cutting_bullet = false

func receive_hit(kind: String, source_x: float = 0.0, target_x: float = 0.0, incoming_stance: int = Stance.MIDDLE) -> String:
	if health <= 0:
		return "ignored"
	health = maxi(0, health - (CombatTuning.KNIFE_DAMAGE if kind == "knife" else CombatTuning.GUN_DAMAGE))
	clear_gun()
	clear_reload()
	cancel_posture()
	hitstop_remaining = 0.0
	clear_contact()
	recoil_step = 0.0
	counter_remaining = 0.0
	phase = "hurt" if health > 0 else "dead"
	remaining = 0.20 if health > 0 else 0.0
	return "hit"

func record_knife_contact(target_id: int) -> void:
	hit_targets[target_id] = true

func movement_factor() -> float:
	if gun_sidestep(): return 0.0
	if posture != "stand": return 0.0
	if hitstop_remaining > 0: return 0.0
	if phase in ["dead", "hurt", "stunned"]:
		return 0.0
	if phase.begins_with("knife"):
		return 0.8
	if phase.begins_with("gun"):
		return CombatTuning.GUN_MOVE_FACTOR
	if phase == "reload": return CombatTuning.RELOAD_MOVE_FACTOR
	return 1.0

func snapshot() -> Dictionary:
	var gun: Dictionary = {"gun_shots":gun_shots,"gun_queued":gun_queued,"gun_clock":gun_clock,"gun_last_fire":gun_last_fire,"gun_angle":gun_angle,"gun_dodge_until":gun_dodge_until}
	gun.merge(base_snapshot())
	gun.merge({"contact_kind":contact_kind,"contact_age":contact_age,"contact_defender":contact_defender,"cutting_bullet":cutting_bullet})
	gun.merge({"reload_clock":reload_clock,"reload_loaded":reload_loaded})
	return gun

func base_snapshot() -> Dictionary:
	return {"buffered_evasion":buffered_evasion.duplicate(),"startup_pose_offset":startup_pose_offset,"step_motion_time":step_motion_time,"step_remaining":step_remaining,"step_axis":step_axis,"step_kind":step_kind,"step_cooldown":step_cooldown,"health": health,"death_visual":death_visual.duplicate(true), "ammo": ammo, "facing": facing, "stance": stance, "action_stance": action_stance, "phase": phase, "remaining": remaining, "counter": counter_remaining, "shot_cooldown": shot_cooldown, "action_id": action_id,"blade_angle":blade_angle,"target_angle":target_angle,"guard_angle":guard_angle,"slash_angle":slash_angle,"action_start_angle":action_start_angle,"startup_duration":startup_duration,"view_clock":view_clock,"posture":posture,"posture_time":posture_time,"posture_exit_duration":posture_exit_duration,"auto_dodge_kind":auto_dodge_kind,"auto_dodge_remaining":auto_dodge_remaining,"queued_knife":queued_knife.duplicate(),"dodge_attack_latched":dodge_attack_latched,"walk_distance":walk_distance,"hitstop":hitstop_remaining,"reaction_animation":reaction_animation,"reaction_frame":reaction_frame,"frozen_cut":frozen_cut.duplicate(true),"return_guard":return_guard,"recoil_remaining":recoil_remaining,"recoil_time_left":recoil_time_left,"windup_from":windup_from,"windup_transition_left":windup_transition_left,"windup_transition_duration":windup_transition_duration}

func apply_snapshot(data: Dictionary) -> void:
	reload_clock = float(data.get("reload_clock",0.0))
	reload_loaded = bool(data.get("reload_loaded",false))
	contact_kind = str(data.get("contact_kind",""))
	contact_age = float(data.get("contact_age",10.0))
	contact_defender = bool(data.get("contact_defender",false))
	cutting_bullet = bool(data.get("cutting_bullet",false))
	gun_shots = int(data.get("gun_shots",0))
	gun_queued = bool(data.get("gun_queued",false))
	gun_clock = float(data.get("gun_clock",0.0))
	gun_last_fire = float(data.get("gun_last_fire",0.0))
	gun_angle = float(data.get("gun_angle",0.0))
	gun_dodge_until = float(data.get("gun_dodge_until",0.0))
	buffered_evasion = Dictionary(data.get("buffered_evasion",{})).duplicate()
	startup_pose_offset = float(data["startup_pose_offset"])
	step_remaining = float(data["step_remaining"])
	step_axis = float(data["step_axis"])
	step_kind = String(data["step_kind"])
	step_cooldown = float(data["step_cooldown"])
	step_motion_time = float(data["step_motion_time"])
	health = int(data["health"])
	death_visual = Dictionary(data["death_visual"]).duplicate(true)
	ammo = int(data["ammo"])
	facing = int(data["facing"])
	stance = int(data["stance"])
	action_stance = int(data["action_stance"])
	phase = str(data["phase"])
	remaining = float(data["remaining"])
	counter_remaining = float(data["counter"])
	shot_cooldown = float(data["shot_cooldown"])
	action_id = int(data["action_id"])
	blade_angle = float(data["blade_angle"])
	target_angle = float(data["target_angle"])
	guard_angle = float(data["guard_angle"])
	slash_angle = float(data["slash_angle"])
	action_start_angle = float(data["action_start_angle"])
	startup_duration = float(data["startup_duration"])
	view_clock = float(data["view_clock"])
	posture = str(data["posture"])
	posture_time = float(data["posture_time"])
	posture_exit_duration = float(data["posture_exit_duration"])
	auto_dodge_kind = str(data["auto_dodge_kind"])
	auto_dodge_remaining = float(data["auto_dodge_remaining"])
	queued_knife = Dictionary(data["queued_knife"]).duplicate()
	dodge_attack_latched = bool(data["dodge_attack_latched"])
	walk_distance = float(data["walk_distance"])
	hitstop_remaining = float(data["hitstop"])
	reaction_animation = str(data["reaction_animation"])
	reaction_frame = int(data["reaction_frame"])
	frozen_cut = Dictionary(data["frozen_cut"]).duplicate(true)
	return_guard = float(data["return_guard"])
	recoil_remaining = float(data["recoil_remaining"])
	recoil_time_left = float(data["recoil_time_left"])
	recoil_step = 0.0
	windup_from = float(data["windup_from"])
	windup_transition_left = float(data["windup_transition_left"])
	windup_transition_duration = float(data["windup_transition_duration"])
