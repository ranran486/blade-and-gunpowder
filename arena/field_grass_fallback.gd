extends MeshInstance2D

# Sparse, world-anchored pixel grass. Only tip vertices move in the shader;
# no background resampling, brightness wave, per-frame mesh build or combat RNG.
const SHADER = preload("res://arena/field_grass_fallback.gdshader")
var clumps: Array[Dictionary] = []
var built_width: float = -1.0

func _init() -> void:
	var finish := ShaderMaterial.new(); finish.shader = SHADER; material = finish
	z_index = 1

func rebuild(width: float) -> void:
	width = maxf(640.0,width)
	if width == built_width: return
	built_width = width; clumps.clear()
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var coordinates := PackedVector2Array()
	var indices := PackedInt32Array()
	var left: float = 320-width*0.5
	# Index-derived variations preserve the same roots across viewport changes.
	for index in range(floori(left/46)-1,ceili((left+width)/46)+1):
		var phase: float = index*2.399963
		var root_point := Vector2(index*46+sin(phase)*13,CombatTuning.FLOOR_Y+2+fposmod(index*3.71,9.0))
		var height: float = 18.0+fposmod(index*7.17,10.0)
		clumps.append({"root":root_point,"height":height})
		for blade in 5:
			var root_blade: Vector2 = root_point+Vector2((blade-2)*2.1,0)
			var tall: float = height*(0.65+0.35*sin(blade*1.7+phase)*sin(blade*1.7+phase))
			var lean: float = sin(phase+blade*2.3)*3.2
			var tone: Color = [Color("414c30"),Color("53613b"),Color("65734b"),Color("78835a")][posmod(index+blade,4)]
			var start: int = vertices.size()
			for section in 4:
				var amount: float = section/3.0
				var center: Vector2 = root_blade+Vector2(lean*amount*amount,-tall*amount)
				var half_width: float = lerpf(0.85,0.18,amount)
				for side in [-1.0,1.0]:
					vertices.append(center+Vector2(side*half_width,0))
					colors.append(tone)
					coordinates.append(Vector2(phase+blade*0.18,amount))
				if section > 0:
					var end: int = start+section*2
					indices.append_array(PackedInt32Array([end-2,end-1,end,end-1,end+1,end]))
	var arrays: Array = []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices; arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = coordinates; arrays[Mesh.ARRAY_INDEX] = indices
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh = geometry
