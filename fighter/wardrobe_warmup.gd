extends RefCounted

# One upcoming look, at most two pages. Never block on an unfinished loader.
# Holding these references lets the normal bounded WardrobeArt cache reuse them.
var pending: Array[String] = []
var textures: Array[Texture2D] = []
var wanted: Array[String] = []
var queued: Array[String] = []

func stage(id: String) -> void:
	wanted.clear(); queued.clear(); textures.clear()
	for relative in WardrobeArt.page_paths(id):
		var path: String = WardrobeArt.ROOT+relative
		if ResourceLoader.exists(path) and not wanted.has(path): wanted.append(path)
	queued.assign(wanted)
	poll()

func poll() -> void:
	for path in pending.duplicate():
		var status: int = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		# Failed loads own a token too; collect it so repaired resources can retry.
		if status in [ResourceLoader.THREAD_LOAD_LOADED,ResourceLoader.THREAD_LOAD_FAILED]:
			var texture: Texture2D = ResourceLoader.load_threaded_get(path) as Texture2D
			if texture != null and wanted.has(path) and not textures.has(texture): textures.append(texture)
		pending.erase(path)
	if pending.is_empty():
		for path in queued:
			if ResourceLoader.load_threaded_request(path,"Texture2D") == OK: pending.append(path)
		queued.clear()

func _notification(what: int) -> void:
	# ResourceLoader requests must be collected even when a scene closes. Joining
	# at teardown is safe; normal polls/cancellation never wait for unfinished IO.
	if what == NOTIFICATION_PREDELETE:
		for path in pending: ResourceLoader.load_threaded_get(path)
