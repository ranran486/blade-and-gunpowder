extends RefCounted

static var ambience_cache: Dictionary = {}
static var surface_cache: Dictionary = {}

static func ambient(kind: String) -> AudioStreamWAV:
	var group: String = "rain" if kind in ["rain","storm"] else ("water" if kind == "waterfall" else "air")
	if ambience_cache.has(group): return ambience_cache[group]
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS; stream.mix_rate = 22050
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD; stream.loop_begin = 0; stream.loop_end = 22050*3
	var bytes := PackedByteArray(); bytes.resize(stream.loop_end*2)
	var random := RandomNumberGenerator.new(); random.seed = 91271+group.hash()
	var low: float = 0.0; var deep: float = 0.0
	for index in stream.loop_end:
		var time: float = index/22050.0
		var noise: float = random.randf_range(-1.0,1.0)
		low = lerpf(low,noise,0.06 if group == "water" else 0.018)
		deep = lerpf(deep,low,0.014)
		var wave: float = noise*0.28+low*0.60 if group == "rain" else (noise*0.10+low*1.1 if group == "water" else low*1.8+deep*0.8)
		var envelope: float = smoothstep(0.0,0.02,time)*smoothstep(0.0,0.02,3.0-time)
		wave *= envelope*(0.85+0.15*cos(time*TAU/3.0))
		bytes.encode_s16(index*2,int(clampf(wave,-0.8,0.8)*27000.0))
	stream.data = bytes; ambience_cache[group] = stream
	return stream

static func surface(kind: String, slash: bool) -> AudioStreamWAV:
	var key: String = kind+("-cut" if slash else "-step")
	if surface_cache.has(key): return surface_cache[key]
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS; stream.mix_rate = 22050
	var count: int = 4410 if slash else 2646
	var bytes := PackedByteArray(); bytes.resize(count*2)
	var random := RandomNumberGenerator.new(); random.seed = key.hash()+32791
	var low: float = 0.0
	for index in count:
		var progress: float = float(index)/count
		var noise: float = random.randf_range(-1.0,1.0)
		low = lerpf(low,noise,0.22 if kind in ["rain","storm","waterfall"] else 0.09)
		var envelope: float = smoothstep(0.0,0.03,progress)*pow(1.0-progress,3.0)
		var wave: float = (noise*0.16+low*0.95)*envelope
		bytes.encode_s16(index*2,int(clampf(wave,-0.85,0.85)*28000.0))
	stream.data = bytes; surface_cache[key] = stream
	return stream

# Deterministic, filtered noise: no external audio or source-asset dependency.
static func thunder() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(22050 * 3 * 2)
	var random := RandomNumberGenerator.new()
	random.seed = 34711
	var low: float = 0.0
	var deep: float = 0.0
	for index in 22050 * 3:
		var time: float = float(index) / 22050.0
		low = lerpf(low, random.randf_range(-1.0, 1.0), 0.045)
		deep = lerpf(deep, low, 0.025)
		var envelope: float = (1.0-exp(-time*28.0))*exp(-time*1.6)
		var wave: float = (low*2.0+deep*3.0+sin(time*103.0)*0.05)*envelope
		data.encode_s16(index*2, int(clampf(wave,-0.95,0.95)*32767))
	stream.data = data
	return stream
