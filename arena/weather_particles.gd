extends Node2D

# Two depth passes share one immutable mesh; all falling/drifting is on the GPU.
const SHADER = preload("res://arena/weather_particles.gdshader")
const MODES := {"rain":0,"storm":0,"snow":1,"wind":2,"dust":3,"motes":4,"fog":5,"waterfall":6}
const COUNTS := {"rain":220,"storm":220,"snow":160,"wind":36,"dust":64,"motes":44,"fog":16,"waterfall":112}
var kind: String = ""
var particle_count: int = 0
var builds: int = 0
var built_extent := Vector2.ZERO
var far := MeshInstance2D.new()
var near := MeshInstance2D.new()

func _init() -> void:
	for layer in [far,near]:
		var finish := ShaderMaterial.new(); finish.shader = SHADER
		layer.material = finish; add_child(layer)
	far.z_index = -1; near.z_index = 1
	near.material.set_shader_parameter("front_layer",true)

func configure(weather: String, extent: Vector2, light_x: float) -> void:
	extent.x = maxf(640,extent.x)
	for layer in [far,near]:
		layer.material.set_shader_parameter("light_x",light_x)
	if weather == kind and extent == built_extent: return
	kind = weather; built_extent = extent; builds += 1
	particle_count = int(COUNTS.get(weather,36))
	var vertices := PackedVector2Array(); var colors := PackedColorArray()
	var uv := PackedVector2Array(); var indices := PackedInt32Array()
	for index in particle_count:
		var base: int = vertices.size()
		var seed: float = fposmod(index*0.61803398875+0.13,1.0)
		var seed2: float = fposmod(index*0.754877666+0.39,1.0)
		var depth: float = fposmod(index*0.414213562+0.07,1.0)
		for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
			# Keep CPU culling bounds valid although the shader places each quad.
			vertices.append(Vector2(320-extent.x*0.5,CombatTuning.FLOOR_Y-extent.y*0.7)+corner*extent); uv.append(corner)
			colors.append(Color(seed,seed2,depth,float(index)/particle_count))
		indices.append_array(PackedInt32Array([base,base+1,base+2,base,base+2,base+3]))
	var arrays: Array = []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices; arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	far.mesh = mesh; near.mesh = mesh
	var area := Vector4(320-extent.x*0.5,CombatTuning.FLOOR_Y-extent.y*0.7,extent.x,extent.y)
	for layer in [far,near]:
		layer.material.set_shader_parameter("weather_mode",int(MODES.get(weather,2)))
		layer.material.set_shader_parameter("area",area)

func advance(clock: float, flash: float, first: Vector4, second: Vector4) -> void:
	for layer in [far,near]:
		layer.material.set_shader_parameter("clock",clock)
		layer.material.set_shader_parameter("flash_strength",flash)
		layer.material.set_shader_parameter("actor0",first)
		layer.material.set_shader_parameter("actor1",second)
