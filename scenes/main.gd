extends Node2D

var actors: Array[Fighter] = []
var simulation := DuelSimulation.new()
var rounds := RoundState.new()
var cpu := CpuInput.new()
var trainer := TrainingInput.new()
var hud := GameHud.new()
var mode: String = "training"
var sparks: Array[Dictionary] = []
var seen_events: Dictionary = {}
var pending_events: Array[Dictionary] = []
var bullet_view_time: float = 0.0
var sound_shot := AudioStreamPlayer.new()
var sound_hit := AudioStreamPlayer.new()
var room := RoomSession.new()
var round_serial: int = 0
var snapshot_clock: float = 0.0
var target_positions: Array[Vector2] = []
var local_player: int = 0
var arena_camera := Camera2D.new()
var blood_effect := BloodSpray.new()
var source_effects: Array[Dictionary] = []
var ambience_sounds: Array[AudioStreamPlayer] = []
var sound_cursor: int = 0
var contact_overlay := Node2D.new()
var environment := preload("res://arena/map_environment.gd").new()
var round_presentation := preload("res://core/round_presentation.gd").new()
var wardrobe_warmup := preload("res://fighter/wardrobe_warmup.gd").new()
var active_warmups: Array[RefCounted] = [preload("res://fighter/wardrobe_warmup.gd").new(),preload("res://fighter/wardrobe_warmup.gd").new()]
var active_warmup_ids: Array[String] = ["",""]
var identity_markers: Array[Node2D] = []
static var render_art_warmed: bool = false

func _ready() -> void:
	# Parse the cosmetic directory before play, not at the first death transition.
	WardrobeArt.catalog()
	CorpseGeometry.prewarm()
	ReferenceSound.prewarm()
	prewarm_render_art()
	TouchControls.install_actions()
	add_child(arena_camera)
	update_framing()
	get_viewport().size_changed.connect(update_framing)
	create_arena()
	for index in 2:
		var actor := Fighter.new()
		actor.name = "Blue" if index == 0 else "Red"
		actor.actor_color = Color.WHITE
		add_child(actor)
		actors.append(actor)
		var marker := preload("res://fighter/identity_marker.gd").new()
		actor.add_child(marker); identity_markers.append(marker)
	# Like the web demo, fragments and contact flashes pass in front of
	# the finished actor/slash layers instead of being concealed beneath them.
	contact_overlay.z_index = 2
	add_child(contact_overlay)
	contact_overlay.draw.connect(draw_contact_effects)
	simulation.actors = actors
	simulation.effect.connect(on_effect)
	add_child(hud)
	hud.wardrobe_panel.appearance_changed.connect(func(index: int,id: String) -> void:
		actors[index].appearance_id = id; actors[index].refresh_view(0))
	hud.wardrobe_panel.load_preferences()
	for actor in actors:
		for page in WardrobeArt.page_paths(actor.appearance_id):
			WardrobeArt.resource(page,actor.appearance_id)
	hud.wardrobe_panel.visibility_changed.connect(func() -> void:
		if hud.wardrobe_panel.visible: cancel_local_selection())
	hud.touch.phase_source = func() -> bool: return actors[local_player].combat.can_adjust_pose()
	hud.touch.start_source = func() -> bool: return actors[local_player].combat.can_start_knife()
	hud.touch.release_source = func() -> bool: return actors[local_player].combat.can_release_knife()
	hud.touch.cut_state_source = func() -> Dictionary:
		var state: CombatState = actors[local_player].combat
		return {"action":state.action_id,"alive":state.health > 0,"phase":state.phase,"left":state.remaining+state.hitstop_remaining,"free":state.queued_knife.is_empty() and state.buffered_evasion.is_empty() and state.step_remaining <= 0}
	hud.touch.posture_source = func() -> String: return actors[local_player].combat.posture
	hud.touch.ammo_source = func() -> int: return actors[local_player].combat.ammo
	hud.touch.state_source = func() -> String: return actors[local_player].combat.phase
	hud.touch.facing_source = func() -> int: return actors[local_player].combat.facing
	hud.touch.evasion_source = func() -> bool: return actors[local_player].combat.can_prepare_evasion()
	hud.touch.motion_status_source = local_motion_status
	hud.swords_only_applied.connect(func(enabled: bool) -> void:
		set_cpu_swords_only(enabled)
		if room.role == "offline" and mode == "cpu": restart_match())
	hud.difficulty_applied.connect(func(index: int) -> void:
		if room.role == "offline" and mode == "cpu" and cpu.difficulty != index: restart_match())
	hud.training_applied.connect(func(index: int) -> void:
		if room.role == "offline" and mode == "training" and trainer.pattern != index: restart_match())
	hud.collision_toggle.toggled.connect(func(enabled: bool) -> void:
		hud.touch.show_input_status = enabled
		for actor in actors: actor.show_collision = enabled)
	hud.menu.visibility_changed.connect(func() -> void:
		if hud.menu.visible: cancel_local_selection())
	hud.layout_panel.visibility_changed.connect(func() -> void:
		if hud.layout_panel.visible: cancel_local_selection())
	hud.practice_panel.visibility_changed.connect(func() -> void:
		if hud.practice_panel.visible: cancel_local_selection())
	hud.map_panel.visibility_changed.connect(func() -> void:
		if hud.map_panel.visible or hud.wardrobe_panel.visible: cancel_local_selection())
	hud.map_changed.connect(select_map)
	hud.weather_toggle.toggled.connect(func(value: bool) -> void: environment.set_enhanced(value))
	hud.choose_mode.connect(set_mode)
	hud.lobby_requested.connect(func() -> void:
		if room.role != "offline": room.close("已退出当前房间")
		else: hud.show_lobby())
	hud.restart_requested.connect(restart_match)
	room.name = "Room"
	add_child(room)
	room.connected.connect(on_room_connected)
	room.ended.connect(on_room_ended)
	room.snapshot_received.connect(apply_world_snapshot)
	room.effect_received.connect(receive_effect)
	hud.host_requested.connect(host_room)
	hud.join_requested.connect(join_room)
	hud.leave_requested.connect(func() -> void:
		if hud.title_requested.has_connections(): hud.title_requested.emit()
		else: set_mode("training"))
	sound_shot.stream = preload("res://assets/upstream/shoot.wav")
	sound_shot.volume_db = -14
	add_child(sound_shot)
	sound_hit.stream = preload("res://assets/upstream/hit.wav")
	sound_hit.volume_db = -14
	add_child(sound_hit)
	for index in 6:
		var player := AudioStreamPlayer.new()
		player.volume_db = -14
		add_child(player)
		ambience_sounds.append(player)
	environment.game = self
	add_child(environment); move_child(environment,1)
	environment.select_profile(MapCatalog.index_of(hud.preferred_map_id))
	environment.set_enhanced(hud.weather_toggle.button_pressed)
	restart_match()

func select_map(index: int) -> void:
	if room.role == "client": return
	environment.select_profile(index)

func _process(delta: float) -> void:
	hud.set_network_context(room.role)
	wardrobe_warmup.poll()
	for index in actors.size():
		var id: String = actors[index].appearance_id
		if active_warmup_ids[index] != id:
			active_warmup_ids[index] = id
			active_warmups[index].stage(id)
		active_warmups[index].poll()
	var paused: bool = room.role == "offline" and (hud.menu.visible or hud.layout_panel.visible or hud.practice_panel.visible or hud.map_panel.visible or hud.wardrobe_panel.visible or hud.lobby.visible)
	environment.set_paused(paused)
	environment.advance_lighting(0.0 if paused else delta)

func prewarm_render_art() -> void:
	if render_art_warmed or not ReferenceArt.available(): return
	render_art_warmed = true
	for profile in environment.profiles:
		var weather: String = profile["weather"]
		environment.WeatherAudio.ambient(weather)
		if weather not in ["fog","motes"]:
			environment.WeatherAudio.surface(weather,false)
			environment.WeatherAudio.surface(weather,true)
	# Load immutable atlases and prepare frame wrappers before the opening,
	# instead of charging their first use to an attack/evade/reload frame.
	for key in ReferenceArt.manifest.get("sprites",{}): ReferenceArt.texture(key)
	SwordMotion.ensure_loaded()
	for animation in SwordMotion.profiles:
		for index in SwordMotion.profiles[animation].size(): SwordMotion.frame_profile(animation,index)
	ActionArt.texture("")
	for key in ActionArt.frames: ActionArt.texture(key)
	WebEvadeArt.ensure_loaded()
	for key in WebEvadeArt.data.get("frames",{}): WebEvadeArt.texture(key)
	for key in WebEvadeArt.data.get("echoes",{}): WebEvadeArt.texture(key,true)
	GunArt.texture("")
	for key in GunArt.frames: GunArt.texture(key)
	var sprite_value := Sprite2D.new()
	var state := CombatState.new()
	for index in 51: OpeningArt.apply(sprite_value,state,Color.WHITE,index/50.0)
	for index in 121:
		state.reload_clock = index/50.0
		ReloadArt.apply(sprite_value,state,Color.WHITE)
	sprite_value.free()

func create_arena() -> void:
	var ground := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(640, 28)
	shape.shape = rectangle
	ground.position = Vector2(320, CombatTuning.FLOOR_Y + 14)
	ground.add_child(shape)
	add_child(ground)

func set_mode(next_mode: String) -> void:
	room.close()
	local_player = 0
	mode = next_mode
	hud.current_mode = mode; hud.set_network_context(room.role)
	reset_round_presentation()
	hud.hide_lobby()
	hud.set_map_authority(false)
	environment.select_profile(MapCatalog.index_of(hud.preferred_map_id))
	restart_match()

func restart_match() -> void:
	if room.role == "client":
		hud.message.text = "联机重开由房主操作"
		return
	hud.touch.reset_controls(false)
	round_serial += 1
	rounds = RoundState.new()
	rounds.round_id = round_serial
	room.gate.reset(round_serial)
	cpu = CpuInput.new()
	cpu.set_difficulty(hud.difficulty_picker.selected)
	cpu.allow_gun = not hud.cpu_swords_only_toggle.button_pressed
	trainer.set_pattern(hud.training_picker.selected)
	simulation.reset(rounds.round_id)
	apply_round_presentation()
	position_training_partner()
	environment.clear_weather_response()
	rounds.begin_opening()
	sync_opening_view()
	update_identity_markers()
	sparks.clear()
	blood_effect.reset()
	source_effects.clear()
	seen_events.clear()
	pending_events.clear()
	hud.message.text = "自由练习" if mode == "training" else "先赢两局"

func local_command() -> Dictionary:
	if rounds.opening_left > 0 or (room.role == "client" and target_positions.is_empty()) or hud.lobby.visible or hud.menu.visible or hud.layout_panel.visible or hud.practice_panel.visible or hud.map_panel.visible or hud.wardrobe_panel.visible:
		return {}
	return hud.touch.command(actors[local_player].combat.can_adjust_pose())

func sync_opening_view() -> void:
	var opening: bool = rounds.opening_left > 0
	var enabled: bool = not opening and not hud.layout_panel.visible and not hud.practice_panel.visible and not hud.map_panel.visible and not hud.wardrobe_panel.visible and mode != "waiting" and (room.role != "client" or not target_positions.is_empty())
	if enabled != hud.touch.input_enabled: hud.touch.set_input_enabled(enabled)
	for actor in actors:
		if not opening and actor.opening_clock >= 0: hud.message.text = "交锋开始"
		actor.opening_clock = CombatTuning.OPENING_DURATION-rounds.opening_left if opening else -1.0

func local_motion_status() -> String:
	var actor: Fighter = actors[local_player]
	var state: CombatState = actor.combat
	var status: String = "移动可用"
	if state.health <= 0: status = "倒地"
	elif state.hitstop_remaining > 0: status = "碰刀停顿 %d毫秒"%ceili(state.hitstop_remaining*1000)
	elif state.phase in ["stunned","hurt"]: status = "碰刀恢复 %d毫秒"%ceili(state.remaining*1000) if state.phase == "stunned" else "受击恢复"
	elif state.posture != "stand": status = "闪避动作"
	elif state.phase == "reload": status = "换弹中 · 可慢走"
	elif state.step_remaining > 0: status = "后撤中" if state.step_kind == "back" else "踏步中"
	elif hud.touch.foot.axis != 0 and absf(actor.velocity.x) < 1: status = "起步 / 实体限位"
	if not state.buffered_evasion.is_empty(): status += " · 已接闪避" if state.buffered_evasion["kind"] in ["dodge","bullet_dodge"] else " · 已接后撤"
	return status

func set_cpu_swords_only(enabled: bool) -> void:
	cpu.allow_gun = not enabled
	if enabled and mode == "cpu":
		actors[1].combat.cancel_reload()
		simulation.projectiles = simulation.projectiles.filter(func(bullet: DuelProjectile) -> bool: return bullet.owner != 1)
		if actors[1].combat.phase.begins_with("gun"):
			actors[1].combat.clear_gun()
			actors[1].combat.phase = "idle"
			actors[1].combat.remaining = 0

func cancel_local_selection() -> void:
	actors[local_player].combat.cancel_posture()
	hud.touch.reset_controls()
	if room.role == "client" and room.is_ready:
		room.send_command({"cancel_knife":true,"cancel_dodge":true,"knife_hold":false,"crouch":false,"sidestep":false,"move":0.0},rounds.round_id)

func _physics_process(delta: float) -> void:
	if room.role == "client":
		room.send_command(local_command(), rounds.round_id)
		for index in target_positions.size():
			actors[index].position = actors[index].position.lerp(target_positions[index], minf(1.0, delta * 20))
	elif not hud.lobby.visible and mode != "waiting" and (not hud.menu.visible and not hud.layout_panel.visible and not hud.practice_panel.visible and not hud.map_panel.visible and not hud.wardrobe_panel.visible or room.role == "host"):
		if rounds.opening_left > 0:
			rounds.opening_left = maxf(0.0,rounds.opening_left-delta)
			if rounds.opening_left < 0.000001: rounds.opening_left = 0.0
			room.gate.clear_inputs()
		else:
			advance_round(delta)
	if room.role == "host" and room.is_ready:
		snapshot_clock += delta
		if snapshot_clock >= 0.05:
			snapshot_clock = 0.0
			room.send_snapshot(world_snapshot())
	if room.role == "client":
		var view_delta: float = minf(delta, maxf(0.0, 0.05 - bullet_view_time))
		for bullet in simulation.projectiles: bullet.position += bullet.velocity * view_delta
		bullet_view_time += delta
	advance_effects(delta)
	sync_opening_view()
	for actor in actors:
		actor.refresh_view(delta)
	update_identity_markers()
	environment.bind_actor_materials()
	hud.update_status(actors, rounds, mode,local_player)
	queue_redraw()

func advance_round(delta: float) -> void:
	if not rounds.round_ended or rounds.can_continue([actors[0].combat.health,actors[1].combat.health]):
		var enemy_command: Dictionary = {}
		if room.role == "host": enemy_command = room.gate.consume()
		elif mode == "cpu": enemy_command = cpu.command(delta, actors[1], actors[0], simulation.projectiles)
		elif mode == "training": enemy_command = trainer.command(delta,actors[1],actors[0])
		var combat_delta: float = minf(delta,rounds.time_left) if mode != "training" and not rounds.round_ended and actors[0].combat.health > 0 and actors[1].combat.health > 0 else delta
		simulation.step(combat_delta, [local_command(), enemy_command])
	var ended_before: bool = rounds.round_ended
	if rounds.tick(delta, [actors[0].combat.health, actors[1].combat.health], mode == "training",simulation.pending_projectiles()):
		simulation.reset(rounds.round_id)
		apply_round_presentation()
		rounds.begin_opening()
		cpu.reset_round()
		trainer.reset_round()
		position_training_partner()
		environment.clear_weather_response()
		round_serial = rounds.round_id
		room.gate.reset(round_serial)
		hud.touch.reset_controls(false)
		seen_events.clear(); pending_events.clear()
		blood_effect.reset(); source_effects.clear()
	if rounds.round_ended and not ended_before:
		round_presentation.observe_death([actors[0].combat.health,actors[1].combat.health])
		if room.role == "offline" and mode in ["cpu","training"]:
			var next: Dictionary = round_presentation.preview(environment.profile_index,actors[1].appearance_id,WardrobeArt.selectable_ids(),true)
			wardrobe_warmup.stage(String(next.get("look","current")))
		for actor in actors: actor.combat.cancel_reload()
		simulation.emit_effect("motion",0,1,"score",Vector2(320,100))
	if rounds.round_ended: simulation.projectiles.clear()

func apply_round_presentation() -> void:
	if room.role == "client" or not round_presentation.pending: return
	var selection: Dictionary = round_presentation.consume(environment.profile_index,actors[1].appearance_id,WardrobeArt.selectable_ids(),room.role == "offline" and mode in ["cpu","training"])
	if selection.is_empty(): return
	environment.select_profile(int(selection["map"]))
	# Reflect the current arena without persisting a new preferred map.
	hud.map_picker.select(environment.profile_index)
	if selection.has("look"):
		actors[1].appearance_id = selection["look"]
		actors[1].refresh_view(0)

func reset_round_presentation() -> void:
	wardrobe_warmup.stage("current")
	round_presentation.clear()
	for index in actors.size():
		actors[index].appearance_id = hud.wardrobe_panel.appearance_ids[index]
		actors[index].refresh_view(0)
	update_identity_markers()

func update_identity_markers() -> void:
	for index in identity_markers.size():
		var caption: String = "▼你" if index == local_player else ("◇AI" if mode in ["cpu","training"] else "◇对手")
		identity_markers[index].set_identity(caption,actors[index].combat.health > 0)

func position_training_partner() -> void:
	if room.role == "offline" and mode == "training" and trainer.pattern in [1,2,3]:
		actors[0].position.x = 278.0; actors[1].position.x = 362.0

func advance_effects(delta: float) -> void:
	for spark in sparks: spark["time"] -= delta
	for item in source_effects: item["clock"] += delta
	source_effects = source_effects.filter(func(item: Dictionary) -> bool: return float(item["clock"])*18 < int(ReferenceArt.manifest["sprites"][item["animation"]]["frames"]))
	sparks = sparks.filter(func(spark: Dictionary) -> bool: return float(spark["time"]) > 0)
	blood_effect.advance(delta,actors)

func receive_effect(data: Dictionary) -> void:
	if int(data["round"]) < rounds.round_id: return
	if int(data["round"]) > rounds.round_id:
		if pending_events.size() < 128: pending_events.append(data)
		return
	var id: int = int(data["event"])
	if seen_events.has(id): return
	seen_events[id] = true
	play_effect(data)

func on_effect(data: Dictionary) -> void:
	if room.role == "host" and room.is_ready: room.send_effect(data)
	play_effect(data)

func play_effect(data: Dictionary) -> void:
	var result: String = data["result"]
	var native: AudioStream = ReferenceSound.stream(data)
	if data.get("kind","") == "motion":
		if native != null:
			var player: AudioStreamPlayer = ambience_sounds[sound_cursor%ambience_sounds.size()]
			sound_cursor += 1
			player.stream = native; player.volume_db = -23 if result == "step" else -15; player.play()
		return
	if result == "fire":
		sound_shot.stream = native if native != null else preload("res://assets/upstream/shoot.wav")
		sound_shot.play()
	elif result in ["block","clash","bind","cut","reflect"] and native != null:
		var player: AudioStreamPlayer = ambience_sounds[sound_cursor%ambience_sounds.size()]
		sound_cursor += 1
		player.stream = native; player.volume_db = -14; player.pitch_scale = 1; player.play()
	else:
		sound_hit.stream = native if native != null else preload("res://assets/upstream/hit.wav")
		sound_hit.pitch_scale = 1.0 if native != null else (1.5 if result in ["block", "clash", "bind", "cut", "cancel"] else 1.0)
		sound_hit.play()
	if result != "fire": hud.notify_event({"hit":"命中","block":"招架成功 · 可快反击","clash":"刀剑相撞","bind":"刀身磕碰 · 无反击奖励","cut":"切碎子弹","reflect":"精准弹反","cancel":"子弹抵消"}.get(result,""))
	if result in ["cut","reflect"] and int(data.get("target",-1)) in [0,1]:
		actors[int(data["target"])].blade_glint_remaining = 0.075
	var duration: float = {"fire":0.11,"block":0.16,"bind":0.10,"reflect":0.17,"cut":0.50,"clash":0.21}.get(result,0.15)
	sparks.append({"position":data["position"],"time":duration,"duration":duration,"result":result,"angle":data.get("angle",0.0),"facing":data.get("facing",1),"outgoing":data.get("outgoing",Vector2.ZERO),"incoming":data.get("incoming",Vector2.ZERO)})
	if result in ["hit","sever","corpse_hit"] and data.get("kind","") in ["knife","gun"]:
		# The source gush is superseded by an attached pressure jet. A fixed
		# gush would duplicate the burst and drift away from the moving wound.
		blood_effect.emit(data,actors)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		hud.touch.reset_controls()
		for actor in actors: actor.combat.cancel_posture()
		if room != null and room.role != "offline":
			room.close("切到后台，已退出联机对局")

func host_room() -> void:
	var error: Error = room.host()
	if error != OK:
		hud.lobby_status.text = "创建失败：端口可能已被占用"
		return
	mode = "waiting"
	hud.lobby_status.text = "房主地址：" + room.local_addresses() + "\n等待另一台手机加入"

func join_room(ip: String) -> void:
	var error: Error = room.join(ip)
	if error != OK:
		hud.lobby_status.text = "请输入有效的房主 IPv4 地址"
		return
	mode = "waiting"
	hud.lobby_status.text = "正在连接房主……"

func on_room_connected() -> void:
	mode = "lan"
	local_player = 1 if room.role == "client" else 0
	reset_round_presentation()
	hud.hide_lobby()
	hud.set_map_authority(room.role == "client")
	if room.role == "host":
		restart_match()
	hud.message.text = "你控制右方" if local_player == 1 else "你控制左方；房主负责重开"

func on_room_ended(reason: String) -> void:
	mode = "training"
	local_player = 0
	reset_round_presentation()
	target_positions.clear()
	hud.set_map_authority(false)
	environment.select_profile(MapCatalog.index_of(hud.preferred_map_id))
	restart_match()
	hud.show_lobby()
	hud.lobby_status.text = reason

func world_snapshot() -> Dictionary:
	var fighters: Array[Dictionary] = []
	for actor in actors:
		fighters.append({"position": actor.position, "velocity": actor.velocity, "combat": actor.combat.snapshot(),"corpse":actor.corpse.snapshot()})
	return {"round": rounds.snapshot(), "fighters": fighters, "projectiles": simulation.projectile_snapshot(),
		"arena":{"map":environment.profiles[environment.profile_index]["id"],"clock":environment.environment_clock}}

func apply_world_snapshot(data: Dictionary) -> void:
	var previous_round: int = rounds.round_id
	if int(data["round"]["round"]) < rounds.round_id: return
	if room.role == "client":
		var arena: Dictionary = data.get("arena",{})
		var index: int = MapCatalog.index_of(arena.get("map","field_day"))
		var changed: bool = index != environment.profile_index
		if changed: environment.select_profile(index)
		environment.apply_clock(float(arena.get("clock",0.0)),changed)
		hud.set_map_authority(true,index)
	rounds.apply_snapshot(data["round"])
	if previous_round != rounds.round_id:
		hud.touch.reset_controls(false)
		seen_events.clear()
		sparks.clear()
		blood_effect.reset()
		source_effects.clear()
	simulation.round_id = rounds.round_id
	simulation.apply_projectiles(data["projectiles"])
	bullet_view_time = 0.0
	var queued: Array[Dictionary] = pending_events.duplicate()
	pending_events.clear()
	for event in queued: receive_effect(event)
	target_positions.clear()
	for index in 2:
		var fighter_data: Dictionary = data["fighters"][index]
		target_positions.append(fighter_data["position"])
		if previous_round != rounds.round_id:
			actors[index].position = fighter_data["position"]
			actors[index].corpse = CorpseBody.new()
			actors[index].corpse_view.reset()
		actors[index].velocity = fighter_data["velocity"]
		actors[index].combat.apply_snapshot(fighter_data["combat"])
		actors[index].corpse.apply_snapshot(fighter_data.get("corpse",{}))
		actors[index].interpolate_corpse = true
	if previous_round != rounds.round_id: environment.clear_weather_response()
	sync_opening_view()

func _exit_tree() -> void:
	room.close()

func update_framing() -> void:
	var size_value: Vector2 = get_viewport().get_visible_rect().size
	# Keep the feet at 70% height, leaving the foreground for thumb controls.
	arena_camera.position = Vector2(320,CombatTuning.FLOOR_Y-size_value.y*0.2)
	queue_redraw()

func _draw() -> void:
	contact_overlay.queue_redraw()
	var extra: Vector2 = (get_viewport().get_visible_rect().size-Vector2(640,360)).max(Vector2.ZERO)
	var left: float = -extra.x/2
	var width: float = 640+extra.x
	var height: float = 360+extra.y
	var top: float = CombatTuning.FLOOR_Y-height*0.7
	var bottom: float = CombatTuning.FLOOR_Y+height*0.3
	draw_arena_background(left,width,top,bottom)
	for stain in blood_effect.stains:
		var shade: Color = [Color("641922"),Color("7f2027"),Color("92272d")][int(stain["shade"])]
		for bit in 8:
			if not int(stain["pattern"]) & (1 << bit): continue
			var offset := Vector2((bit%4-1.5)*float(stain["width"])/4,float(bit/4))
			draw_rect(Rect2((Vector2(stain["position"])+offset).round(),Vector2(maxf(1,float(stain["width"])/4),1)),shade)
	for drop in blood_effect.drops:
		if float(drop["age"]) < 0: continue
		var point: Vector2 = Vector2(drop["position"]).round()
		var speed: Vector2 = drop["velocity"]
		var image: Texture2D = ReferenceArt.texture(drop["animation"]) if ReferenceArt.available() else null
		if image != null:
			# The five-frame source animation is the drop's shape cycle, not its
			# lifetime. It flies until ground contact, then becomes a floor stain.
			var frame: int = (int(float(drop["age"])*18)+int(drop["shape"]))%5
			var flip: float = -1.0 if speed.x < 0 else 1.0
			draw_set_transform(point,speed.angle(),Vector2(flip,1)*(0.6+int(drop["size"])*0.35))
			draw_texture_rect_region(image,Rect2(-3,-2,7,3),Rect2(frame*7,0,7,3))
			draw_set_transform(Vector2.ZERO)
		else: draw_rect(Rect2(point,Vector2.ONE*int(drop["size"])),Color("891d26"))
	for item in source_effects:
		var info: Dictionary = ReferenceArt.manifest["sprites"][item["animation"]]
		var size_value := Vector2(info["size"][0],info["size"][1])
		var origin := Vector2(info["origin"][0],info["origin"][1])
		draw_set_transform(Vector2(item["position"]).round(),0,Vector2(int(item.get("facing",1))*2,2))
		draw_texture_rect_region(ReferenceArt.texture(item["animation"]),Rect2(-origin,size_value),Rect2(int(float(item["clock"])*18)*size_value.x,0,size_value.x,size_value.y))
		draw_set_transform(Vector2.ZERO)
func draw_arena_background(left: float,width: float,top: float,bottom: float) -> void:
	if is_instance_valid(environment) and environment.environment_texture != null: return
	var reference_background: Texture2D = ReferenceArt.texture("bg_fieldday") if ReferenceArt.available() else null
	if reference_background != null:
		# One uniform scale for sky and field; never stretch the two independently.
		var source_size: Vector2 = reference_background.get_size()
		var background_scale: float = maxf(width/source_size.x,maxf((CombatTuning.FLOOR_Y-top)/132,(bottom-CombatTuning.FLOOR_Y)/(source_size.y-132)))
		var drawn_size: Vector2 = source_size*background_scale
		draw_texture_rect(reference_background,Rect2(Vector2(320-drawn_size.x/2,CombatTuning.FLOOR_Y-132*background_scale),drawn_size),false)
	else:
		draw_texture_rect(preload("res://assets/upstream/sky.webp"), Rect2(left, top, width, bottom-top), false)
		draw_texture_rect(preload("res://assets/upstream/distant_platforms_2.webp"), Rect2(left, 120, width, bottom-120), false, Color(0.5, 0.65, 0.75, 0.7))
		draw_rect(Rect2(left, CombatTuning.FLOOR_Y, width, bottom-CombatTuning.FLOOR_Y), Color("344a49"))
		draw_line(Vector2(0, CombatTuning.FLOOR_Y), Vector2(640, CombatTuning.FLOOR_Y), Color("b4c6a4"), 2)

func draw_contact_effects() -> void:
	for bullet in simulation.projectiles:
		var direction: Vector2 = bullet.velocity.normalized()
		contact_overlay.draw_line(bullet.position-direction*16,bullet.position,Color(0.94,0.96,1.0,0.30),1)
		contact_overlay.draw_line(bullet.position-direction*5,bullet.position,Color(1.0,1.0,1.0,0.72),1.5)
		contact_overlay.draw_line(bullet.position-direction*CombatTuning.BULLET_HEAD_LENGTH,bullet.position,CombatTuning.BULLET_RETURN_COLOR if bullet.reflections > 0 else CombatTuning.BULLET_HEAD_COLOR,CombatTuning.BULLET_HEAD_WIDTH)
	for spark in sparks:
		var point: Vector2 = spark["position"]
		if spark["result"] == "fire":
			contact_overlay.draw_set_transform(point, float(spark["angle"])*int(spark["facing"]), Vector2(int(spark["facing"]),1))
			var extent: float = 7+8*float(spark["time"])/0.11
			contact_overlay.draw_colored_polygon(PackedVector2Array([Vector2(-2,0),Vector2(5,-5),Vector2(4,-2),Vector2(extent,0),Vector2(4,2),Vector2(5,5)]),Color("ed9c35"))
			contact_overlay.draw_line(Vector2.ZERO,Vector2(extent-3,0),Color("fff1ad"),3)
			contact_overlay.draw_set_transform(Vector2.ZERO)
			continue
		if spark["result"] in ["block","clash","bind","cut","reflect"]:
			var elapsed: float = float(spark["duration"])-float(spark["time"])
			var lifetime: float = {"block":0.16,"clash":0.21,"bind":0.10,"cut":0.17,"reflect":0.17}[spark["result"]]
			var age: float = elapsed/lifetime
			var reflected: bool = spark["result"] == "reflect"
			var melee: bool = spark["result"] in ["block","clash","bind"]
			var tint := Color("bcf1ef") if reflected else Color("ffc770")
			tint.a = maxf(0,1-age)
			if melee: tint = Color(1,(159+70*tint.a)/255.0,112.0/255,tint.a)
			var rays: int = {"clash":11,"bind":3,"block":7,"cut":8,"reflect":8}[spark["result"]]
			for index in rays:
				if age >= 1: break
				var direction := Vector2.from_angle(float(index)*TAU/rays+0.2)
				if melee: direction = Vector2.from_angle(float(spark["angle"])+(index%2)*PI+(float(index/2)-float(rays)/4)*0.27)
				var radius: float = 2+elapsed*(26+index%4*15) if melee else 1.5+elapsed*10
				var length: float = (2 if spark["result"] == "bind" else 4)*(1-age) if melee else (4 if reflected else 2.5)+elapsed*32.5-radius
				var start: Vector2 = point+direction*radius+(Vector2(0,elapsed*elapsed*60) if melee else Vector2.ZERO)
				contact_overlay.draw_line(start,start+direction*length,tint,1)
			if elapsed < (0.04 if melee else 0.055) and spark["result"] != "bind":
				if melee:
					contact_overlay.draw_line(point-Vector2(3,0),point+Vector2(3,0),Color("fff5dc"),1)
					contact_overlay.draw_line(point-Vector2(0,3),point+Vector2(0,3),Color("fff5dc"),1)
				else: contact_overlay.draw_rect(Rect2(point-Vector2(1.5,1.5),Vector2(3.5,3.5)),Color("fff7df"))
			if spark["result"] == "cut":
				var incoming: Vector2 = Vector2(spark["incoming"]).normalized()
				for side in [-1,1]:
					var fragment: Vector2 = point+incoming*elapsed*50+Vector2(0,side*elapsed*58+100*elapsed*elapsed)
					var rotation: Vector2 = Vector2.from_angle(side*(0.45+elapsed*4))*3.5
					var fade: float = maxf(0,1-elapsed/0.5)
					var fragment_tint := Color("f2cc66"); fragment_tint.a = fade
					var seam_tint := Color("5b3824"); seam_tint.a = fade
					contact_overlay.draw_line(fragment-rotation,fragment+rotation,seam_tint,3)
					contact_overlay.draw_line(fragment-rotation,fragment+rotation,fragment_tint,2)
					var cut_face: Vector2 = rotation.normalized().orthogonal()*1.5
					contact_overlay.draw_line(fragment-rotation-cut_face,fragment-rotation+cut_face,seam_tint,1)
			continue
		# Real wounds already emit blood and the fighter's hit reaction. The
		# old diagnostic X must never compete with the finished contact art.
		if spark["result"] == "cancel":
			var age: float = 1-float(spark["time"])/float(spark["duration"])
			var tint := Color("ffe2a6"); tint.a = 1-age
			for index in 5:
				var direction: Vector2 = Vector2.from_angle(index*TAU/5+0.3)
				var tip: Vector2 = point+direction*(2+age*9)
				contact_overlay.draw_line(tip-direction*2,tip,tint,1)
			if age < 0.25: contact_overlay.draw_circle(point,1.5,Color("fff7df"))

func _unhandled_input(event: InputEvent) -> void:
	var cancel: bool = event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B and event.pressed)
	if hud.wardrobe_panel.visible and cancel:
		hud.set_menu_open(true); hud.menu_first.grab_focus(); get_viewport().set_input_as_handled()
