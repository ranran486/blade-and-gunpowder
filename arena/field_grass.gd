extends "res://arena/field_grass_fallback.gd"

# Approved native silhouettes, generated offline; the old grass survives missing art.
const ART_PATH := "res://assets/local_first_cut/grass_art.json"
const TEXTURE_PATH := "res://assets/local_first_cut/field_grass_atlas.png"
const NATIVE_SHADER = preload("res://arena/field_grass.gdshader")
var atlas: Dictionary = {}
var native_art: bool = false
var builds: int = 0

func _init(metadata_path: String = ART_PATH, texture_path: String = TEXTURE_PATH) -> void:
	super()
	if not FileAccess.file_exists(metadata_path) or not ResourceLoader.exists(texture_path): return
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(metadata_path)) != OK: return
	if not valid_art(parser.data): return
	var image: Texture2D = load(texture_path) as Texture2D
	if image == null or image.get_size() != Vector2(128,32): return
	atlas = parser.data; native_art = true
	texture = image; texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var finish := ShaderMaterial.new(); finish.shader = NATIVE_SHADER; material = finish

func valid_art(data: Variant) -> bool:
	if not data is Dictionary or not numeric_array_matches(data.get("atlas_size"),[128,32]): return false
	var entries: Variant = data.get("entries")
	if not entries is Array or entries.size() != 2: return false
	for index in 2:
		if not entries[index] is Dictionary: return false
		if not numeric_array_matches(entries[index].get("rect"),[2+index*20,2,16,12]): return false
	var haze: Variant = data.get("haze")
	if not haze is Dictionary: return false
	for id in ["field_day","field_moon","field_storm"]:
		var pair: Variant = haze.get(id)
		if not pair is Array or pair.size() != 2: return false
		for rgb in pair:
			if not rgb is Array or rgb.size() != 3: return false
			for value in rgb:
				if not (value is float or value is int): return false
				if not is_finite(float(value)) or float(value) < 0 or float(value) > 1: return false
	return true

func numeric_array_matches(values: Variant, expected: Array) -> bool:
	if not values is Array or values.size() != expected.size(): return false
	for index in expected.size():
		if not (values[index] is float or values[index] is int): return false
		if float(values[index]) != float(expected[index]): return false
	return true

func match_profile(id: String) -> void:
	if not native_art or not atlas["haze"].has(id): return
	var colors: Array = atlas["haze"][id]
	material.set_shader_parameter("haze_left",Vector3(colors[0][0],colors[0][1],colors[0][2]))
	material.set_shader_parameter("haze_right",Vector3(colors[1][0],colors[1][1],colors[1][2]))

func variation(index: int,salt: int) -> float:
	return fposmod(sin(index*127.1+salt*311.7)*43758.5453,1.0)

func rebuild(width: float) -> void:
	width = maxf(width,640.0)
	if width == built_width: return
	if not native_art:
		super.rebuild(width); return
	built_width = width; builds += 1; clumps.clear()
	var left: float = 320.0-width*0.5
	for patch in range(floori(left/102.0)-1,ceili((left+width)/102.0)+1):
		var center: float = patch*102.0+20.0+variation(patch,1)*28.0
		var count: int = 2+floori(variation(patch,2)*3.0)
		var phase: float = variation(patch,3)
		for index in count:
			var key: int = patch*7+index
			var tall: bool = variation(key,4) < 0.24
			var height: float = lerpf(21.0,27.0,variation(key,5)) if tall else lerpf(10.5,17.0,variation(key,5))
			var root_point := Vector2(center+(index-(count-1)*0.5)*13.0+variation(key,6)*7.0,
				CombatTuning.FLOOR_Y+2.0+variation(key,7)*10.0)
			clumps.append({"root":root_point,"height":height,"kind":key%2 if key >= 0 else posmod(key,2),
				"phase":fposmod(phase+index*0.035,1.0),"haze":0.55,"tall":tall,
				"flip":variation(key,8) > 0.5})
	# The native background already supplies the dense foreground grass bed.
	# Do not paste the rectangular 32x23 foreground tile into the fighting lane.
	clumps.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a["root"].y < b["root"].y)
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var coordinates := PackedVector2Array()
	var indices := PackedInt32Array()
	for clump in clumps:
		var rect: Array = atlas["entries"][clump["kind"]]["rect"]
		var size_value := Vector2(float(rect[2]),float(rect[3]))
		var scale_value: float = float(clump["height"])/size_value.y
		var span: float = size_value.x*scale_value
		var base: Vector2 = clump["root"]
		var start: int = vertices.size()
		for section in 7:
			var amount: float = section/6.0
			for side in [0.0,1.0]:
				vertices.append(base+Vector2((side-0.5)*span,-amount*float(clump["height"])))
				var source_side: float = 1.0-side if clump["flip"] else side
				coordinates.append(Vector2((float(rect[0])+source_side*size_value.x)/128.0,(float(rect[1])+(1.0-amount)*size_value.y)/32.0))
				colors.append(Color(float(clump["phase"]),amount,clampf(base.x/640.0,0.0,1.0),float(clump["height"])/32.0))
			if section > 0:
				var end: int = start+section*2
				indices.append_array(PackedInt32Array([end-2,end-1,end,end-1,end+1,end]))
	var arrays: Array = []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices; arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = coordinates; arrays[Mesh.ARRAY_INDEX] = indices
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh = geometry
