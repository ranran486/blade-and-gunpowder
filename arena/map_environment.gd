class_name ArenaEnvironment
extends Node2D

# Visual-only component shared by the release scene and its review adapter.
var game: Node2D
var actors: Array[Fighter]:
	get: return game.actors
var last_thunder_cycle: int = -1
const LIGHT_SHADER = preload("res://arena/actor_light.gdshader")
const BACKGROUND_SHADER = preload("res://arena/background_weather.gdshader")
const WeatherAudio = preload("res://arena/weather_audio.gd")
var profiles: Array = JSON.parse_string(FileAccess.get_file_as_string("res://arena/profiles.json"))
var profile_index: int = 0
var environment_texture: Texture2D
var snow_ground: Texture2D
var background_layer := Node2D.new()
var background_material := ShaderMaterial.new()
var thunder_player := AudioStreamPlayer.new()
var thunder_events: int = 0
var enhanced: bool = true
var environment_clock: float = 0.0
var shadows := Node2D.new()
var atmosphere := Node2D.new()
var field_grass: MeshInstance2D
var weather_particles: Node2D
var weather_interaction: Node2D
var ambient_player: AudioStreamPlayer
var surface_players: Array[AudioStreamPlayer] = []
var surface_cursor: int = 0
var last_surface_sound: float = -1.0
var weather_paused: bool = false
var lit_materials: Dictionary = {}
var original_materials: Dictionary = {}
var recolor_flags: Dictionary = {}
var shared_materials: Dictionary = {}
var actor_sprites: Dictionary = {}
var actor_child_counts: Dictionary = {}
var profile_dirty: bool = true
var visual_dirty: bool = true
var last_clock: float = -INF
var last_flash: float = -1.0
var last_strength: float = -1.0
var shadow_signature: int = -1

func _ready() -> void:
	background_material.shader = BACKGROUND_SHADER
	background_layer.name = "WeatherBackground"; background_layer.z_index = -10
	background_layer.material = background_material
	add_child(background_layer); background_layer.draw.connect(draw_weather_background)
	field_grass = preload("res://arena/field_grass.gd").new()
	field_grass.name = "RootedGrass"; add_child(field_grass)
	weather_particles = preload("res://arena/weather_particles.gd").new()
	weather_interaction = preload("res://arena/weather_interaction.gd").new()
	ambient_player = AudioStreamPlayer.new()
	weather_particles.name = "LayeredWeather"; atmosphere.add_child(weather_particles)
	weather_interaction.name = "WeatherResponse"; atmosphere.add_child(weather_interaction)
	weather_interaction.surface_touched.connect(play_surface_sound)
	add_child(ambient_player)
	for index in 2:
		var player := AudioStreamPlayer.new(); add_child(player); surface_players.append(player)
	add_child(shadows); shadows.draw.connect(draw_shadows)
	atmosphere.z_index = 0; add_child(atmosphere); atmosphere.draw.connect(draw_atmosphere)
	# Draw rain above actors, but below combat contacts and the HUD.
	atmosphere.top_level = true
	thunder_player.stream = WeatherAudio.thunder(); thunder_player.volume_db = -14
	add_child(thunder_player)
	get_viewport().size_changed.connect(invalidate_geometry)
	select_profile(0)

func select_profile(index: int) -> void:
	profile_index = clampi(index,0,profiles.size()-1)
	field_grass.match_profile(str(profiles[profile_index]["id"]))
	weather_interaction.reset(str(profiles[profile_index]["weather"]),actors)
	last_surface_sound = -1.0
	configure_ambient()
	environment_texture = ReferenceArt.texture(str(profiles[profile_index]["background"]))
	snow_ground = ReferenceArt.texture("bg_dirtsnow") if profiles[profile_index]["weather"] == "snow" else null
	thunder_player.stop()
	environment_clock = 0.0; last_thunder_cycle = -1
	background_layer.visible = environment_texture != null
	profile_dirty = true
	invalidate_geometry()
	update_lighting(0.0)

func set_enhanced(value: bool) -> void:
	enhanced = value
	background_layer.visible = environment_texture != null
	background_layer.material = background_material if value else null
	visual_dirty = true
	weather_particles.visible = value; weather_interaction.visible = value
	weather_interaction.clear(actors)
	configure_ambient()
	if not value:
		thunder_player.stop()
		for player in surface_players: player.stop()
		for item in original_materials:
			if is_instance_valid(item): item.material = original_materials[item]
	update_lighting(0.0)

func set_paused(value: bool) -> void:
	if value != weather_paused and not value: weather_interaction.sync_actors(actors)
	weather_paused = value
	thunder_player.stream_paused = value
	ambient_player.stream_paused = value
	for player in surface_players: player.stream_paused = value

func configure_ambient() -> void:
	var weather: String = profiles[profile_index]["weather"]
	ambient_player.stop()
	ambient_player.stream = WeatherAudio.ambient(weather)
	if weather not in ["fog","motes"]:
		WeatherAudio.surface(weather,false); WeatherAudio.surface(weather,true)
	ambient_player.volume_db = -30.0 if weather in ["motes","fog","wind"] else -25.0
	ambient_player.stream_paused = weather_paused
	if enhanced: ambient_player.play()

func play_surface_sound(weather: String, slash: bool) -> void:
	if not enhanced or weather_paused or environment_clock-last_surface_sound < 0.09: return
	if weather in ["fog","motes"]: return
	last_surface_sound = environment_clock
	var player: AudioStreamPlayer = surface_players[surface_cursor%surface_players.size()]
	surface_cursor += 1; player.stream = WeatherAudio.surface(weather,slash)
	player.volume_db = -27.0 if slash else -24.0; player.play()

func clear_weather_response() -> void:
	weather_interaction.clear(actors)
	for player in surface_players: player.stop()

func apply_clock(value: float, changed_map: bool = false) -> void:
	if not is_finite(value) or value < 0.0: return
	if value < environment_clock: last_surface_sound += value-environment_clock
	environment_clock = value
	if changed_map: last_thunder_cycle = int(floor((value-1.85)/8.0))
	update_lighting(0.0)

func _draw() -> void:
	var extent: Vector2 = get_viewport().get_visible_rect().size
	var width: float = maxf(640,extent.x)
	draw_arena_background(320-width/2,width,CombatTuning.FLOOR_Y-extent.y*0.7,CombatTuning.FLOOR_Y+extent.y*0.3)

func invalidate_geometry() -> void:
	visual_dirty = true
	if field_grass != null: field_grass.rebuild(get_viewport().get_visible_rect().size.x)
	weather_particles.configure(str(profiles[profile_index]["weather"]),get_viewport().get_visible_rect().size,float(profiles[profile_index]["light_x"]))
	background_layer.queue_redraw()
	shadows.queue_redraw(); atmosphere.queue_redraw(); queue_redraw()

func configure_material(material_value: ShaderMaterial, recolor: bool) -> void:
	var profile: Dictionary = profiles[profile_index]
	material_value.set_shader_parameter("recolor_cloth",recolor)
	material_value.set_shader_parameter("ambient_tint",Color(profile["ambient"]))
	material_value.set_shader_parameter("key_tint",Color(profile["key"]))
	material_value.set_shader_parameter("light_position",Vector2(profile["light_x"],CombatTuning.FLOOR_Y+float(profile["light_y"])))
	material_value.set_shader_parameter("light_radius",float(profile["radius"]))
	material_value.set_shader_parameter("key_strength",light_strength())
	material_value.set_shader_parameter("flash_strength",weather_flash())

func lighting_material(recolor: bool) -> ShaderMaterial:
	if not shared_materials.has(recolor):
		var material_value := ShaderMaterial.new()
		material_value.shader = LIGHT_SHADER
		configure_material(material_value,recolor)
		shared_materials[recolor] = material_value
	return shared_materials[recolor]

func bind_actor_materials() -> void:
	# Source animation adapters restore their own material on refresh. Rebind
	# after physics without advancing weather or resending frame uniforms.
	var profile: Dictionary = profiles[profile_index]
	var strength: float = light_strength()
	var flash: float = weather_flash()
	var shadow_state: Array = [enhanced,profile_index,flash]
	if profile["id"] in ["temple_rain","interior_dawn"]: shadow_state.append(strength)
	for actor in actors:
		var distance_value: float = actor.position.distance_to(Vector2(profile["light_x"],CombatTuning.FLOOR_Y+float(profile["light_y"])))
		var falloff: float = 1.0-smoothstep(0.0,float(profile["radius"]),distance_value)
		var corpse_tint: Color = Color(profile["ambient"])+Color(profile["key"])*strength*falloff
		corpse_tint = corpse_tint.lerp(Color(1.45,1.58,1.78),flash*0.65)
		corpse_tint.a = 1.0
		actor.corpse_view.modulate = corpse_tint if enhanced else Color.WHITE
		actor.death_view.modulate = corpse_tint if enhanced else Color.WHITE
		if actor_child_counts.get(actor,-1) != actor.get_child_count():
			actor_child_counts[actor] = actor.get_child_count()
			actor_sprites[actor] = []
			for child in actor.get_children():
				if child is Sprite2D and child != actor.evade_echo: actor_sprites[actor].append(child)
		for sprite_value: Sprite2D in actor_sprites[actor]:
			if not original_materials.has(sprite_value) or sprite_value.material != lit_materials.get(sprite_value):
				original_materials[sprite_value] = sprite_value.material
				recolor_flags[sprite_value] = sprite_value.material == ReferenceArt.PALETTE_MATERIAL
			if enhanced:
				var lighting: ShaderMaterial = lighting_material(recolor_flags[sprite_value])
				lit_materials[sprite_value] = lighting
				if sprite_value.material != lighting: sprite_value.material = lighting
		if not enhanced: continue
		shadow_state.append_array([actor.position,actor.combat.health > 0])
		for child in [actor.sprite,actor.holster_sprite,actor.sheath_sprite,actor.rigid_blade_sprite]:
			shadow_state.append_array([child.visible,child.texture,child.frame,child.hframes,child.vframes,child.transform,child.offset,child.centered])
	var signature: int = hash(shadow_state)
	if signature != shadow_signature:
		shadow_signature = signature
		shadows.queue_redraw()

func update_lighting(delta: float) -> void:
	# Kept for review adapters/captures that refresh actors explicitly.
	advance_lighting(delta)
	bind_actor_materials()

func advance_lighting(delta: float) -> void:
	if weather_paused: delta = 0.0
	var previous: float = environment_clock
	environment_clock += delta
	var profile: Dictionary = profiles[profile_index]
	var flash: float = weather_flash()
	var strength: float = light_strength()
	var clock_changed: bool = environment_clock != last_clock
	if enhanced:
		weather_interaction.advance(delta,environment_clock,actors)
		var first: Vector4 = actor_weather_force(0)
		var second: Vector4 = actor_weather_force(1)
		weather_particles.advance(environment_clock,flash,first,second)
		if field_grass.native_art:
			field_grass.material.set_shader_parameter("actor0",first)
			field_grass.material.set_shader_parameter("actor1",second)
	else:
		if visual_dirty and field_grass.native_art:
			field_grass.material.set_shader_parameter("actor0",Vector4.ZERO)
			field_grass.material.set_shader_parameter("actor1",Vector4.ZERO)
	field_grass.visible = str(profile["id"]).begins_with("field") and profile["weather"] in ["wind","storm"]
	if field_grass.visible:
		var grass_material: ShaderMaterial = field_grass.material
		if clock_changed or visual_dirty: grass_material.set_shader_parameter("clock",environment_clock)
		if profile_dirty or visual_dirty:
			grass_material.set_shader_parameter("wind_strength",1.0 if enhanced else 0.0)
		if profile_dirty or visual_dirty:
			var tone: Color = Color(profile["ambient"])+Color(profile["key"])*float(profile["strength"])*0.5 if enhanced else Color.WHITE
			tone.a = 1.0; grass_material.set_shader_parameter("tint",tone)
		if flash != last_flash or visual_dirty: grass_material.set_shader_parameter("flash_strength",flash)
	if profile_dirty:
		for recolor in shared_materials: configure_material(shared_materials[recolor],recolor)
	if enhanced and (clock_changed or visual_dirty):
		if flash != last_flash or visual_dirty: background_material.set_shader_parameter("flash_strength",flash)
		for material_value: ShaderMaterial in shared_materials.values():
			if strength != last_strength or visual_dirty: material_value.set_shader_parameter("key_strength",strength)
			if flash != last_flash or visual_dirty: material_value.set_shader_parameter("flash_strength",flash)
	if enhanced and profile["weather"] == "storm" and delta > 0.0:
		# One distant rumble, 0.65 seconds after each flash; never retrigger on redraw.
		var cycle: int = int(floor((environment_clock-1.85)/8.0))
		if cycle >= 0 and cycle > last_thunder_cycle and previous < 1.85+cycle*8.0:
			last_thunder_cycle = cycle
			thunder_events += 1; thunder_player.play()
	# Material binding belongs to physics. Corpse masks retain their own
	# shaders and receive only this world-space exposure modulation.
	for actor in actors:
		var distance_value: float = actor.position.distance_to(Vector2(profile["light_x"],CombatTuning.FLOOR_Y+float(profile["light_y"])))
		var falloff: float = 1.0-smoothstep(0.0,float(profile["radius"]),distance_value)
		var corpse_tint: Color = Color(profile["ambient"])+Color(profile["key"])*strength*falloff
		corpse_tint = corpse_tint.lerp(Color(1.45,1.58,1.78),flash*0.65); corpse_tint.a = 1.0
		actor.corpse_view.modulate = corpse_tint if enhanced else Color.WHITE
		actor.death_view.modulate = corpse_tint if enhanced else Color.WHITE
	if enhanced and (flash != last_flash or profile["id"] in ["temple_rain","interior_dawn"] and strength != last_strength): shadows.queue_redraw()
	if visual_dirty or enhanced and clock_changed:
		atmosphere.queue_redraw()
		if visual_dirty or flash != last_flash or profile["weather"] == "waterfall": queue_redraw()
	profile_dirty = false; visual_dirty = false
	last_clock = environment_clock; last_flash = flash; last_strength = strength

func actor_weather_force(index: int) -> Vector4:
	if index >= actors.size(): return Vector4.ZERO
	var actor: Fighter = actors[index]
	if actor.combat.health <= 0: return Vector4.ZERO
	var speed: float = clampf(actor.velocity.x/100.0,-1.0,1.0)
	var cut: float = actor.combat.facing if actor.combat.phase == "knife_active" else 0.0
	return Vector4(actor.position.x,actor.position.y,speed,cut)

func weather_flash(at_time: float = -1.0) -> float:
	if not enhanced or profiles[profile_index]["weather"] != "storm": return 0.0
	var phase: float = fposmod(environment_clock if at_time < 0.0 else at_time,8.0)
	return smoothstep(1.15,1.21,phase)*(1.0-smoothstep(1.25,1.62,phase))*0.78

func draw_weather_background() -> void:
	if environment_texture == null: return
	var extent: Vector2 = get_viewport().get_visible_rect().size
	var fitted: Rect2 = fit_background(maxf(640,extent.x),extent.y)
	background_layer.draw_texture_rect(environment_texture,fitted,false)
	if snow_ground != null: background_layer.draw_texture_rect(snow_ground,fitted,false)

func light_strength() -> float:
	var profile: Dictionary = profiles[profile_index]
	var pulse: float = sin(environment_clock*1.7)*0.65+sin(environment_clock*3.1)*0.35
	return float(profile["strength"])*(1.0+pulse*float(profile["pulse"]))

func fit_background(width: float,height: float) -> Rect2:
	if environment_texture == null: return Rect2(Vector2.ZERO,Vector2(width,height))
	var source_size: Vector2 = environment_texture.get_size()
	# Interiors need their own floor anchor: do not plant feet on a shoji panel.
	var anchor: float = float(profiles[profile_index].get("floor_anchor",132.0))
	var scale_value: float = maxf(width/source_size.x,maxf(height*0.7/anchor,height*0.3/(source_size.y-anchor)))
	var drawn_size: Vector2 = source_size*scale_value
	return Rect2(Vector2(320-drawn_size.x/2,CombatTuning.FLOOR_Y-anchor*scale_value),drawn_size)

func draw_arena_background(left: float,width: float,top: float,bottom: float) -> void:
	if environment_texture == null:
		return
	var flash: float = weather_flash()
	if flash > 0.0:
		var x: float = left+width*0.76
		var points := PackedVector2Array([Vector2(x,top),Vector2(x-11,top+26),Vector2(x+2,top+43),Vector2(x-21,top+77),Vector2(x-16,top+98),Vector2(x-34,top+130)])
		draw_polyline(points,Color(0.58,0.71,1.0,flash*0.28),3)
		draw_polyline(points,Color(0.88,0.94,1.0,flash*0.92),1)
		draw_polyline(PackedVector2Array([points[2],points[2]+Vector2(18,17),points[2]+Vector2(26,41)]),Color(0.80,0.89,1.0,flash*0.52),1)
		draw_line(points[3],points[3]+Vector2(-19,21),Color(0.80,0.89,1.0,flash*0.4),1)
	if enhanced and profiles[profile_index]["weather"] == "waterfall":
		var fitted: Rect2 = fit_background(width,bottom-top)
		var scale_value: float = fitted.size.x/288.0
		for column in [[118.0,87.0],[190.0,126.0],[213.0,127.0],[253.0,128.0],[284.0,128.0]]:
			for segment in 7:
				var y: float = fposmod(segment*17.0+environment_clock*49.0,float(column[1])-10.0)
				var point: Vector2 = fitted.position+Vector2(column[0]+sin(segment*1.7)*1.5,y)*scale_value
				draw_line(point.round(),(point+Vector2(0,(4+segment%3)*scale_value)).round(),Color(0.84,0.93,1.0,0.15+segment%2*0.06),2)

func shadow_projection(actor: Fighter) -> Transform2D:
	var profile: Dictionary = profiles[profile_index]
	var direction: float = float(profile["direction"])
	if profile["id"] in ["temple_rain","interior_dawn"]:
		direction = (actor.position.x-float(profile["light_x"]))/150.0
	return Transform2D(Vector2(1,0),Vector2(-direction,-float(profile["shadow_depth"])),Vector2(actor.position.x,CombatTuning.FLOOR_Y+1))

func draw_shadows() -> void:
	if not enhanced: return
	var profile: Dictionary = profiles[profile_index]
	if profile["id"] in ["temple_rain","interior_dawn"]:
		# Restrained ground bounce shares the actor light's clock and warm source.
		for index in range(8,0,-1):
			var tint := Color(profile["key"])
			tint.a = light_strength()*0.009
			shadows.draw_ellipse(Vector2(profile["light_x"],CombatTuning.FLOOR_Y+6),index*21.0,index*2.7,tint)
	for actor in actors:
		if actor.combat.health <= 0: continue
		# A short contact shadow plus the exact visible source frame projection.
		shadows.draw_set_transform(Vector2(actor.position.x,CombatTuning.FLOOR_Y+1))
		shadows.draw_ellipse(Vector2.ZERO,12.0,1.5,Color(0.04,0.035,0.055,0.22))
		for child in [actor.sprite,actor.holster_sprite,actor.sheath_sprite,actor.rigid_blade_sprite]:
			if not child.visible or child.texture == null: continue
			shadows.draw_set_transform_matrix(shadow_projection(actor)*child.transform)
			var texture_size: Vector2 = child.texture.get_size()
			var frame_size := texture_size/Vector2(child.hframes,child.vframes)
			var frame_position := Vector2(child.frame%child.hframes,child.frame/child.hframes)*frame_size
			shadows.draw_texture_rect_region(child.texture,child.get_rect(),Rect2(frame_position,frame_size),Color(0.045,0.035,0.065,float(profile["shadow_alpha"])*(1.0-weather_flash()*0.45)))
	shadows.draw_set_transform_matrix(Transform2D.IDENTITY)

func draw_atmosphere() -> void:
	# Cached GPU layers and bounded interaction nodes own weather drawing now.
	pass
