# Movement adapted from godot-demo-projects/2d/platformer/player/player.gd.
# Copyright (c) Godot Engine contributors; MIT, see third_party/godot-demo-projects.
class_name Fighter
extends CharacterBody2D

const SURFACE_MATERIAL = preload("res://fighter/surface_finish.tres")

var appearance_id: String = "current"
var control_axis: float = 0.0
var facing: int = 1
var actor_color: Color = Color.WHITE
var sprite: Sprite2D
var animation_clock: float = 0.0
var opening_clock: float = -1.0
var combat := CombatState.new()
var flash_remaining: float = 0.0
var reference_art := ReferenceArt.new()
var sword_sprite := Sprite2D.new()
var holster_sprite := Sprite2D.new()
var sheath_sprite := Sprite2D.new()
var rigid_blade_sprite := Sprite2D.new()
var evade_echo := Sprite2D.new()
var web_evade_active: bool = false
var blade_glint := Node2D.new()
var blade_glint_remaining: float = 0.0
var show_collision: bool = false
var collision_overlay := Node2D.new()
var death_view := DeathView.new()
var corpse := CorpseBody.new()
var corpse_view := CorpseView.new()
var interpolate_corpse: bool = false

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var collider := CollisionShape2D.new()
	var body_shape := RectangleShape2D.new()
	body_shape.size = Vector2(30, 64)
	collider.shape = body_shape
	collider.position.y = -32
	add_child(collider)
	var echo_material := ShaderMaterial.new()
	echo_material.shader = preload("res://fighter/evade_echo.gdshader")
	evade_echo.material = echo_material
	evade_echo.name = "EvadeOriginalPoseWithHolster"
	add_child(evade_echo); evade_echo.hide()
	sprite = Sprite2D.new()
	sprite.texture = preload("res://assets/upstream/robot.webp")
	sprite.hframes = 8
	sprite.vframes = 8
	sprite.frame = 42
	sprite.position.y = -30
	sprite.scale = Vector2(0.9, 0.9)
	sprite.modulate = actor_color
	add_child(sprite)
	holster_sprite.name = "WaistHolster"
	sheath_sprite.name = "SwordSheath"
	add_child(sheath_sprite)
	add_child(holster_sprite)
	rigid_blade_sprite.name = "NativeRigidBlade"
	add_child(rigid_blade_sprite)
	rigid_blade_sprite.hide()
	sword_sprite.name = "SourceSlash"
	add_child(sword_sprite)
	sword_sprite.hide()
	add_child(blade_glint)
	blade_glint.draw.connect(draw_blade_glint)
	# Draw the diagnostic volumes above the complete source sprites.
	add_child(collision_overlay)
	collision_overlay.draw.connect(draw_collision_volumes)
	add_child(death_view)
	death_view.reset()
	add_child(corpse_view)
	corpse_view.reset()

func advance_movement(delta: float) -> void:
	# Retains upstream acceleration/gravity; stance facing and explicit-delta motion are updated.
	velocity.y = minf(700.0, velocity.y + 980.0 * delta)
	var movement_factor: float = combat.movement_factor()
	var desired_velocity: float = signf(control_axis) * CombatTuning.WALK_SPEED * movement_factor
	var rate: float = CombatTuning.MOVE_BRAKE if is_zero_approx(desired_velocity) else (CombatTuning.MOVE_REVERSE if velocity.x*desired_velocity < 0 else CombatTuning.MOVE_ACCEL)
	velocity.x = move_toward(velocity.x, desired_velocity, rate * delta) if movement_factor > 0 else 0.0
	if combat.step_motion_time > 0 and movement_factor > 0:
		var length: float = CombatTuning.BACKSTEP_DISTANCE if combat.step_kind == "back" else CombatTuning.STEP_DISTANCE
		velocity.x = combat.step_axis*length/CombatTuning.STEP_DURATION*combat.step_motion_time/delta
	facing = combat.facing
	var old_x: float = position.x
	var collision: KinematicCollision2D = move_and_collide(velocity * delta)
	if collision != null:
		velocity = velocity.slide(collision.get_normal())
		# Continue the remaining motion along the floor, as move_and_slide does,
		# while keeping an explicit delta for simulation and capture tools.
		var slide_collision: KinematicCollision2D = move_and_collide(collision.get_remainder().slide(collision.get_normal()))
		if slide_collision != null: velocity = velocity.slide(slide_collision.get_normal())
	position.x = clampf(position.x, CombatTuning.LEFT_LIMIT, CombatTuning.RIGHT_LIMIT)
	if is_equal_approx(position.x,old_x): velocity.x = 0.0
	if combat.phase == "idle" and combat.posture == "stand":
		combat.walk_distance = fmod(combat.walk_distance+absf(position.x-old_x),CombatTuning.WALK_CYCLE_DISTANCE)
	if not ReferenceArt.available():
		sprite.scale.x = 0.9 * facing
		sprite.frame = int(animation_clock * 12.0) % 8 if absf(velocity.x) > 5.0 else 42

func reset_actor(x: float, direction: int) -> void:
	evade_echo.hide(); blade_glint_remaining = 0.0
	web_evade_active = false
	position = Vector2(x, CombatTuning.FLOOR_Y)
	velocity = Vector2.ZERO
	control_axis = 0.0
	facing = direction
	combat = CombatState.new()
	corpse = CorpseBody.new()
	corpse_view.reset()
	combat.facing = direction
	flash_remaining = 0.0
	reference_art = ReferenceArt.new()
	death_view.reset()
	sprite.show()

func refresh_view(delta: float) -> void:
	evade_echo.hide()
	web_evade_active = false
	blade_glint_remaining = maxf(0.0,blade_glint_remaining-delta)
	blade_glint.queue_redraw()
	holster_sprite.hide()
	sheath_sprite.hide()
	rigid_blade_sprite.hide()
	collision_overlay.queue_redraw()
	animation_clock += delta
	facing = combat.facing
	flash_remaining = maxf(0.0, flash_remaining - delta)
	sprite.modulate = Color(2, 0.7, 0.7) if flash_remaining > 0 else actor_color
	if opening_clock >= 0 and combat.health > 0 and OpeningArt.apply(sprite,combat,sprite.modulate,opening_clock):
		WardrobeArt.apply(sprite,"opening:%d"%clampi(int(floor((opening_clock+0.000001)*50)),0,50),appearance_id)
		sprite.material = SURFACE_MATERIAL
		sword_sprite.hide(); corpse_view.reset(); death_view.reset()
		queue_redraw()
		return
	if combat.phase == "reload" and combat.health > 0 and ReloadArt.apply(sprite,combat,sprite.modulate):
		WardrobeArt.apply(sprite,"reload:%d"%ReloadMotion.index_at(combat.reload_clock),appearance_id)
		sprite.material = SURFACE_MATERIAL
		sword_sprite.hide(); corpse_view.reset(); death_view.reset()
		queue_redraw()
		return
	if ReferenceArt.available():
		reference_art.refresh(sprite,sword_sprite,combat,velocity,delta,sprite.modulate)
		sword_sprite.material = SURFACE_MATERIAL
		ReloadArt.show_sheath(sheath_sprite,combat,SwordMotion.sample(combat,velocity.x),sprite.modulate)
		WardrobeArt.apply_gear(sheath_sprite,"sheath",appearance_id)
		if combat.health > 0 and not combat.phase.begins_with("gun"):
			var held_pose: Dictionary = SwordMotion.sample(combat,velocity.x)
			GunArt.show_frame(holster_sprite,"holster_%s_%d"%[held_pose["animation"],held_pose["frame"]],combat,sprite.modulate)
			WardrobeArt.apply_gear(holster_sprite,"holster",appearance_id)
		if not corpse.parts.is_empty():
			sprite.hide(); sword_sprite.hide()
			# The visible corpse must be the same geometry that ongoing cuts hit.
			death_view.reset()
			corpse_view.refresh(corpse,actor_color,delta,interpolate_corpse,appearance_id)
			return
		web_evade_active = WebEvadeArt.apply(sprite,evade_echo,combat,velocity.x)
		if web_evade_active:
			sprite.material = SURFACE_MATERIAL
			holster_sprite.hide(); rigid_blade_sprite.hide(); sword_sprite.hide()
		elif ActionArt.apply(sprite,rigid_blade_sprite,combat,velocity.x,sprite.modulate):
			sprite.material = SURFACE_MATERIAL
			holster_sprite.hide()
		apply_appearance()
		if combat.contact_kind in ["block","clash","bind"] and combat.contact_age < 0.12:
			sword_sprite.modulate.a = 0.18
		corpse_view.reset()
		var broken: bool = combat.health <= 0 and not combat.death_visual.is_empty()
		sprite.visible = not broken
		if broken:
			death_view.configure(combat.death_visual,actor_color,appearance_id)
			death_view.advance(delta)
		else: death_view.reset()
		queue_redraw()
		return
	sprite.scale.x = 0.9 * facing
	sprite.frame = 10 if combat.phase.begins_with("gun") else (int(animation_clock * 12.0) % 8 if absf(velocity.x) > 5 else 42)
	sprite.rotation = 0.0 if combat.health > 0 else -PI / 2
	queue_redraw()

func _draw() -> void:
	if combat.health <= 0: return
	# Match the reviewed clash dust: three faint pixels at each planted foot.
	if combat.contact_kind == "clash" and combat.contact_age > 0.04 and combat.contact_age < 0.21:
		var age: float = combat.contact_age
		for index in 3:
			var point := Vector2((index-1)*(2+age*14),-1-age*5).round()
			draw_rect(Rect2(point,Vector2.ONE),Color(137.0/255,130.0/255,105.0/255,95.0/255*(1-age/0.21)))
	var hand := Vector2(14 * facing, -28)
	var pose: Dictionary = SwordMotion.sample(combat,velocity.x)
	var blade: Array[Vector2] = SwordGeometry.points(Vector2.ZERO,pose)
	var ready: bool = combat.phase in ["idle", "knife_startup"]
	if combat.phase.begins_with("gun") and not ReferenceArt.available():
		draw_line(hand, hand + Vector2(24 * facing, 0), Color("f3b55c"), 4)
		if combat.phase == "gun_startup": draw_circle(hand + Vector2(28 * facing, 0), 4, Color("ffad46"))
	elif not ReferenceArt.available():
		draw_line(blade[0],blade[1], Color("8be8fa") if ready else Color("edf2e5"), 3)
		if combat.phase == "knife_active":
			# Every directional cut sweeps across the shared bullet lane.
			draw_arc(Vector2(8 * facing, -28), 37, -1.15 if facing > 0 else PI - 1.15, 1.15 if facing > 0 else PI + 1.15, 16, Color(1, 0.9, 0.65, 0.85), 3)
	if combat.counter_remaining > 0:
		draw_circle(Vector2(0, -58), 3, Color("fff1ad"))

func draw_blade_glint() -> void:
	if blade_glint_remaining <= 0 or combat.health <= 0 or not combat.phase.begins_with("knife"): return
	var points: Array[Vector2] = SwordGeometry.points(Vector2.ZERO,SwordMotion.sample(combat,velocity.x))
	if web_evade_active:
		var pose: Dictionary = SwordMotion.sample(combat,velocity.x).duplicate()
		var grip: Vector2 = pose["grip"]
		var variant: int = CombatTuning.cut_family(combat.slash_angle)
		var weight: float = clampf(-grip.y/50,0,1)*WebEvadeArt.strength(combat)
		pose["grip"] = Vector2(grip.x*(1-[0.08,0.28,0.12][variant]*weight)-[10.0,7.0,8.0][variant]*weight,grip.y+[2.0,0.0,7.0][variant]*weight)
		points = SwordGeometry.points(Vector2.ZERO,pose)
	var fade: float = clampf(blade_glint_remaining/0.075,0.0,1.0)
	blade_glint.draw_line(points[0],points[1],Color(0.72,0.79,0.83,0.16*fade),3)
	blade_glint.draw_line(points[0],points[1],Color(1.0,0.95,0.84,fade),1)

func draw_collision_volumes() -> void:
	if not show_collision or combat.health <= 0: return
	var pose: Dictionary = SwordMotion.sample(combat,velocity.x)
	var blade: Array[Vector2] = SwordGeometry.points(Vector2.ZERO,pose)
	for box in pose["boxes"]: collision_overlay.draw_rect(SwordGeometry.world_box(Vector2.ZERO,pose,box),Color(1,0.3,0.3,0.55),false,1)
	if combat.can_guard():
		collision_overlay.draw_line(blade[0],blade[1],Color(1,0.8,0.25,0.25),(float(pose["radius"])+CombatTuning.GUARD_MARGIN)*2)
	collision_overlay.draw_line(blade[0],blade[1],Color(0.3,1,1,0.8),float(pose["radius"])*2)
	collision_overlay.draw_circle(blade[0],float(pose["radius"]),Color(0.3,1,1,0.8))
	collision_overlay.draw_circle(blade[1],float(pose["radius"]),Color(0.3,1,1,0.8))

func apply_appearance() -> void:
	if appearance_id == "current": return
	var pose: Dictionary = SwordMotion.sample(combat,velocity.x)
	var key: String = "native:%s:%d"%[pose["animation"],sprite.frame]
	if combat.phase.begins_with("gun"): key = "gun:"+String(GunMotion.sample(combat)["key"])
	var web: Dictionary = WebEvadeArt.selection(combat,velocity.x)
	var action: Dictionary = ActionArt.selection(combat,velocity.x)
	if web_evade_active:
		key = "web:"+String(web["key"])
		WardrobeArt.apply(evade_echo,"echo:"+String(web["echo"]),appearance_id)
	elif not action.is_empty() and rigid_blade_sprite.visible:
		key = "action:"+String(action["key"])
	WardrobeArt.apply(sprite,key,appearance_id)
